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

    # A coloured child renders the builder's refusals in the preview error view: escape sequences
    # and that view's own markers break phrases, and the view wraps at the child's width, which
    # differs between platforms. The child therefore runs through a caller script that turns
    # colour off and takes the error view back to NormalView, as the generated callers of
    # InfectiousAgents.Tests.ps1 do; -File cannot give the builder those lines before its first
    # error record. The caller replays the argument tokens through a script block, because an
    # array splat would bind a parameter name as a positional value: a plain name or a name with
    # a colon-bound $true or $false replays bare, a value replays single-quoted, and any other
    # token beginning with a dash throws rather than risk a silent positional binding. Whatever
    # exit code lands in the child's LASTEXITCODE goes on as the child's own — the builder's
    # exit, or one a failing native command leaves behind; every native command the builder
    # runs refuses a failing exit itself, so the tests read the builder's code. A run that
    # neither exits nor throws decides by $?, read within the script block: a call refused at
    # parameter binding leaves it false there and nowhere else.
    $script:BuilderCaller = Join-Path $TestDrive 'Invoke-BuilderChild.ps1'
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
    [System.IO.File]::WriteAllText($script:BuilderCaller, (($callerLines -join "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))

    # What the child wrote, as one text: escape sequences are stripped, whitespace runs
    # collapsed, and the lines joined, so a plain line break cannot split a phrase. The caller
    # already asks the child for plain output, so this normally changes nothing; the preview
    # error view's margin markers would survive this join, which is why the caller, not this
    # normalizer, keeps that decoration out.
    $script:ChildText = {
        param($Lines)
        ((@($Lines) -join ' ') -replace ([char]0x1B + '\[[0-9;]*[A-Za-z]'), '' -replace '\s+', ' ')
    }

    # A child pwsh whose PATH leads with the stubs, run with -File; returns the child's exit code,
    # stdout, and stderr. The fake-* environment variables tell the stubs where to log and what to
    # answer with. The caller's PATH is restored in finally, as in-process environment assignments
    # persist.
    # $EditionMap is the stand-in's slug-to-dataset map of an -EditionSet run;
    # every render-decisions call leaves it $null, which clears the variable.
    # $BuilderPathOverride runs another script in the builder's place; it defaults to the
    # real one. A test gives a copy of the builder from another tree, to point it at a
    # scratch presets.json, or a script that calls the builder with an array literal, as a
    # typed command line does and the replayed arguments cannot.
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
            $argumentsFile = Join-Path $TestDrive ('builder-arguments-' + [guid]::NewGuid().ToString('N') + '.json')
            [System.IO.File]::WriteAllText($argumentsFile, (ConvertTo-Json -InputObject @($Arguments) -Compress -Depth 100))
            $stdout = & $PwshPath -NoProfile -NonInteractive -File $BuilderCaller -Builder $builderToRun -ArgumentsFile $argumentsFile 2>&1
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
    public readonly List<string> HiddenPrompts = new List<string>();
    public readonly List<string> DeclineContains = new List<string>();
    public override PSHostRawUserInterface RawUI => null;
    public override string ReadLine() => "";
    public string HiddenAnswer = "";
    public override SecureString ReadLineAsSecureString() => throw new NotSupportedException();
    public override void Write(string value) { }
    public override void Write(ConsoleColor f, ConsoleColor b, string value) { }
    public override void WriteLine(string value) { }
    public override void WriteErrorLine(string value) { }
    public override void WriteDebugLine(string message) { }
    public override void WriteProgress(long sourceId, ProgressRecord record) { }
    public override void WriteVerboseLine(string message) { }
    public override void WriteWarningLine(string message) { }
    // Read-Host -AsSecureString asks through this. The prompt text arrives as the name of the one
    // SecureString field, caption and message coming empty; the answer itself is never recorded.
    public override Dictionary<string, PSObject> Prompt(string caption, string message, Collection<FieldDescription> descriptions) {
        HiddenPrompts.Add(string.Join(",", descriptions.Select(d => d.Name)));
        return descriptions.All(d => d.ParameterTypeFullName == typeof(SecureString).FullName)
            ? descriptions.ToDictionary(d => d.Name, d => PSObject.AsPSObject(new System.Net.NetworkCredential("", HiddenAnswer).SecurePassword))
            : throw new NotSupportedException();
    }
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
    # carries one of $DeclineContains and yes at every other ask, and $HiddenAnswer at
    # the hidden prompt for the archive's password. Returns what the operator saw: the
    # thrown error, the error and warning streams, the notices of Write-Host, and the
    # prompt records.
    $script:InvokeBuilderAnsweredHost = {
        param($StubsDir, $QuartoLog, $RscriptLog, $DatasetForRscript, $CallText, $DeclineContains, $HiddenAnswer = 'a password for the test')
        $savedPath = $env:PATH
        $savedQuartoLog = ${env:NEOIPC_FAKE_QUARTO_LOG}
        $savedRscriptLog = ${env:NEOIPC_FAKE_RSCRIPT_LOG}
        $savedDataset = ${env:NEOIPC_FAKE_RSCRIPT_DATASET}
        $savedRealRscript = ${env:NEOIPC_FAKE_RSCRIPT_REAL}
        $h = [PromptChoiceAnswerHost]::new()
        foreach ($needle in $DeclineContains) { $h.AnswerUserInterface.DeclineContains.Add($needle) }
        $h.AnswerUserInterface.HiddenAnswer = $HiddenAnswer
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
                Notices  = @($ps.Streams.Information | ForEach-Object { "$_" })
                Prompts  = @($h.AnswerUserInterface.Prompts)
                HiddenPrompts = @($h.AnswerUserInterface.HiddenPrompts)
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

    # The builder requires the report's own generated texts in every non-English
    # language it renders, which scripts/Invoke-Localization.ps1 -Update writes into
    # content.<language>/_sR.yaml beside the source. This suite renders the report's
    # translated sources, and the test job has no localization run; where the texts
    # of a language do not stand, a stand-in goes at that generated path, and the
    # AfterAll below removes exactly what this block wrote. Where the real files
    # stand, this writes nothing and they stay untouched through the run.
    $reportDir = Join-Path $ScriptsDir '..' 'reports' 'Reference-Report'
    $script:StandInTexts = @()
    $script:StandInTextDirs = @()
    $languages = Get-ChildItem -LiteralPath $reportDir -File -Filter 'Reference-Report.*.qmd' |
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
        $presetsObj.presets | Add-Member -NotePropertyName 'one-doi' `
            -NotePropertyValue ([pscustomobject]@{ citationDoi = '10.5281/zenodo.1' })
        $presetsObj | ConvertTo-Json -Depth 100 | Set-Content -LiteralPath $copyPresets -Encoding utf8NoBOM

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
        $joined = & $ChildText $result.Lines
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
        $joined = & $ChildText $result.Lines
        $joined | Should -Match 'the preset carries -Edition'
        $joined | Should -Not -Match 'the preset carries -File'
        Test-Path -LiteralPath $rscriptLog | Should -BeFalse
        Test-Path -LiteralPath $quartoLog | Should -BeFalse
    }

    It 'prints no DOI of a preset in the reports of a set, while a single report takes it' {
        # A preview names no child call, so the renders run against the stand-ins: the generation
        # writes nothing, which leaves the floor and the dataset's edition unread.
        foreach ($set in $true, $false) {
            $quartoLog = Join-Path $TestDrive "callsite-doi-$set-quarto.txt"
            $arguments = @('-Token', $SyntheticToken, '-Preset', 'one-doi', '-OutputDir', (Join-Path $TestDrive "out-doi-$set"))
            if ($set) { $arguments += '-EditionSet' }
            $qmdDir = Join-Path (Split-Path -Parent (Split-Path -Parent $CallSiteBuilder)) 'reports/Reference-Report'
            Get-ChildItem -LiteralPath (Join-Path $ScriptsDir '../reports/Reference-Report') -File |
                Where-Object Name -In 'Reference-Report.qmd', '_quarto.yml', '_quarto-en.yml' |
                Copy-Item -Destination $qmdDir -Force
            $result = & $InvokeBuilder $CallSiteStubsDir $quartoLog (Join-Path $TestDrive 'callsite-doi-rscript.txt') $null $arguments $null $CallSiteBuilder
            $result.Exit | Should -Be 0 -Because (& $ChildText $result.Lines)
            $lines = @(Get-Content -LiteralPath $quartoLog)
            @($lines | Where-Object { $_ -ceq 'render' }) | Should -HaveCount ($set ? 5 : 1)
            @($lines | Where-Object { $_ -like 'citationDoi:*' }) | Should -HaveCount ($set ? 0 : 1)
        }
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

    Context 'The rate interval mode reaches the render' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-cirate'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-ConfidenceIntervals', 'rate'
            )
        }

        It 'the build accepts rate' {
            $Result.Exit | Should -Be 0
        }

        It 'hands the render rate, which the setup reads as the pooled rate''s interval' {
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeConfidenceIntervals:*' }) |
                Should -BeExactly 'includeConfidenceIntervals:''rate'''
        }
    }

    Context 'An interval list mixing all with a component stops the build' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $RscriptLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-mixed-ci'
            # The typed command line's `all,rate` is an array literal to its parser;
            # -File's binder does not form one from separate arguments (it reports a
            # positional parameter instead), so the invocation goes through this
            # script, which spells the literal as a person types it.
            $wrapperText = ('& ''__BUILDER'' -DataFile ''__DATA'' -OutputDir ''__OUT'' -ConfidenceIntervals all,rate' + "`n" + 'exit $LASTEXITCODE')
            $wrapperText = $wrapperText.
                Replace('__BUILDER', $BuilderPath.Replace("'", "''")).
                Replace('__DATA', $Dataset5.Replace("'", "''")).
                Replace('__OUT', $Out.Replace("'", "''"))
            $script:MixedWrapper = Join-Path $TestDrive 'invoke-mixed-ci.ps1'
            [System.IO.File]::WriteAllText($MixedWrapper, $wrapperText)
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @() $null $MixedWrapper
        }

        It 'ends the build with a message naming the stand-alone rule' {
            $Result.Exit | Should -Not -Be 0
            ($Result.Lines -join "`n") | Should -Match 'stand alone' -Because 'the mixed list must say what is wrong with it'
        }

        It 'stops before any data or render step' {
            # The floor gate decodes the dataset through the real Rscript behind
            # the stub, so an empty log means no data step ran at all.
            $quartoCalls = if (Test-Path -LiteralPath $QuartoLog) { @(Get-Content -LiteralPath $QuartoLog) } else { @() }
            $rscriptCalls = if (Test-Path -LiteralPath $RscriptLog) { @(Get-Content -LiteralPath $RscriptLog) } else { @() }
            $quartoCalls | Should -BeNullOrEmpty -Because 'a refused interval list must stop the build before the render'
            $rscriptCalls | Should -BeNullOrEmpty -Because 'a refused interval list must stop the build before the data step'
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

    Context 'A build of two HTML locales' {
        # The second locale is a language the report itself has, which keeps the test true
        # for any language set the report carries.
        # The stubbed Quarto command records the requested profile; it does not render that locale.
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath "$QuartoLog.metafile" -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-two-html-locales'

            $sources = @(Get-ChildItem -LiteralPath (Join-Path $ScriptsDir '../reports/Reference-Report') -Filter 'Reference-Report.*.qmd' |
                Sort-Object Name)
            if ($sources.Count -eq 0) {
                throw 'Reference-Report has no translated source, so the two-locale build has no second language to ask for.'
            }
            $script:SecondLocale = $sources[0].BaseName -replace '^Reference-Report\.', ''
            # The builder renders every locale under its language's profile.
            $script:SecondProfile = ($script:SecondLocale -split '[-_]')[0]
            $script:Result = & $InvokeBuilderScript $StubsDir $QuartoLog $RscriptLog $null (
                "& $(& $Quote $BuilderPath) -DataFile $(& $Quote $Dataset5) -OutputDir $(& $Quote $Out) -OutputLocales @('en', $(& $Quote $SecondLocale)) -OutputFormats 'html'`nexit `$LASTEXITCODE"
            )
        }

        It 'asks each locale''s HTML render to embed its figures once' {
            $Result.Exit | Should -Be 0
            $words = @(Get-Content -LiteralPath $QuartoLog)
            $renderStarts = @(0..($words.Count - 1) | Where-Object { $words[$_] -eq 'render' })
            $renderStarts.Count | Should -Be 2 -Because 'both locales must reach Quarto'

            $profiles = @()
            for ($i = 0; $i -lt $renderStarts.Count; $i++) {
                $end = if ($i + 1 -lt $renderStarts.Count) { $renderStarts[$i + 1] } else { $words.Count }
                $command = @($words[$renderStarts[$i]..($end - 1)])
                $command[$command.IndexOf('--to') + 1] | Should -BeExactly 'html'
                @($command | Where-Object { $_ -eq '--embed-resources' }).Count |
                    Should -Be 1 -Because 'every HTML render, not only the English one, must embed its figures'
                $profiles += $command[$command.IndexOf('--profile') + 1]
            }
            $profiles | Sort-Object | Should -Be (@('en', $SecondProfile) | Sort-Object)
        }
    }

    Context 'The citation title and DOI reach the render' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-citation'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $Out, '-CitationDoi', '10.5281/neoipc.1234567',
                '-CitationEdition', 'January 2027', '-CitationYear', '2027'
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
                Should -BeExactly 'citationEdition:''January 2027'''
        }

        It 'forwards the year of publication as a number' {
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'citationYear:*' }) | Should -BeExactly 'citationYear:2027'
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
            @($params | Where-Object { $_ -like 'citationYear:*' }).Count | Should -Be 0 -Because (
                'a build that names no year leaves it to the report, which reads the analysis period')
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
    if ($args[$i] -eq '--backup-dataset' -and $i + 1 -lt $args.Count) {
        Set-Content -LiteralPath "$($args[$i + 1])" -Value 'archive'
        if (${env:NEOIPC_FAKE_RSCRIPT_BACKUP_LOG}) {
            # The value itself stays out of the log: what is written says only whether the variable
            # that reaches the child is the one the test named, absent, or something else.
            $seen = if (-not [Environment]::GetEnvironmentVariables().Contains('NEOIPC_BACKUP_PASSWORD')) { 'absent' }
                elseif ([Environment]::GetEnvironmentVariable('NEOIPC_BACKUP_PASSWORD') -ceq ${env:NEOIPC_FAKE_RSCRIPT_BACKUP_EXPECT}) { 'expected' }
                else { 'other' }
            Set-Content -LiteralPath ${env:NEOIPC_FAKE_RSCRIPT_BACKUP_LOG} -Value $seen
        }
    }
    if ($args[$i] -eq '--unwithheld-twin' -and $i + 1 -lt $args.Count) {
        $dest = "$($args[$i + 1])" -replace '^[^=]+=', ''
        [void][System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($dest))
        Set-Content -LiteralPath $dest -Value 'twin'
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

        # The stubs with another ending of one of them, in place of its success.
        $script:StubsEnding = {
            param([string]$File, [string]$Ending)
            $stubs = Join-Path $TestDrive "stubs-$([guid]::NewGuid().ToString('N'))"
            Copy-Item -Recurse -LiteralPath $StubsDir -Destination $stubs
            $stub = Join-Path $stubs $File
            $text = (Get-Content -LiteralPath $stub -Raw) -replace 'exit 0\s*$', ''
            Set-Content -LiteralPath $stub -Value "$text$Ending" -Encoding utf8NoBOM
            $stubs
        }

        # A script to run in the builder's place: it calls the builder in a session with the given
        # preference for errors, with arguments that are written as they would be typed.
        $script:SessionWith = {
            param([string]$Preference, [string]$TypedArguments)
            $path = Join-Path $TestDrive "session-$([guid]::NewGuid().ToString('N')).ps1"
            Set-Content -LiteralPath $path -Encoding utf8NoBOM -Value @(
                "`$global:ErrorActionPreference = '$Preference'"
                "& $(& $Quote $BuilderPath) $TypedArguments"
                'if (-not $?) { ''The caller goes on.''; exit 1 }'
            )
            $path
        }

        $script:DatasetsIn = {
            param([string]$Folder)
            @(Get-ChildItem -LiteralPath $Folder -File -Filter '*.json' -ErrorAction SilentlyContinue |
                Where-Object Name -NotLike '*-Build.json').FullName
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
                $dataFiles += @($call | Where-Object { $_ -like 'referenceDataFile:*' } | ForEach-Object { & $ReadQuartoParamValue $_ })
            }
            $dataFiles.Count | Should -Be $script:PublishedEditionSlugs.Count
            @($dataFiles | Select-Object -Unique).Count | Should -Be $script:PublishedEditionSlugs.Count -Because 'no edition renders from another edition''s dataset'
            foreach ($call in $calls) {
                $oIndex = $call.IndexOf('-o')
                $outName = $call[$oIndex + 1]
                $dataFile = & $ReadQuartoParamValue @($call | Where-Object { $_ -like 'referenceDataFile:*' })[0]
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
            $preset.Count | Should -Not -Be 0 -Because 'the preset named for the set build has parameters to hand over'
            $calls = & $CallGroups $QuartoLog 'render'
            $calls.Count | Should -Be $script:PublishedEditionSlugs.Count
            foreach ($parameter in $preset.GetEnumerator()) {
                foreach ($call in $calls) {
                    $pair = @($call | Where-Object { $_ -like "$($parameter.Key):*" })
                    $pair | Should -HaveCount 1 -Because 'an explicit -Preset of a set build reaches every render, the overall render among them'
                    & $ReadQuartoParamValue $pair[0] | Should -Be $parameter.Value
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

    Context 'An edition set build that switches elements on and off' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            # The full preset switches tables on, and so does the element; both name tables that
            # the dataset of a class or range does not hold.
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', (Join-Path $TestDrive 'out-set-elements'),
                '-Preset', 'full', '-EnableElements', 'SurgicalSiteInfectionRates', '-DisableElements', 'RiskDensityRates'
            ) $null
            $script:Calls = & $CallGroups $QuartoLog 'render'
            $script:Overall = @($Calls | Where-Object { $_[$_.IndexOf('-o') + 1] -match '_NeoIPC-Surveillance-Reference-Report\.en\.pdf$' })
            $script:Others = @($Calls | Where-Object { $_[$_.IndexOf('-o') + 1] -notmatch '_NeoIPC-Surveillance-Reference-Report\.en\.pdf$' })
        }

        It 'renders the whole set' {
            $Result.Exit | Should -Be 0
            $Overall | Should -HaveCount 1
            $Others | Should -HaveCount $script:ClassEditionSlugs.Count
        }

        It 'switches the elements on in the overall report' {
            foreach ($key in @((Get-NeoIPCReportPreset -PresetsFilePath $PresetsFile -Name 'full').Keys) + 'includeSsiRateTable') {
                $pair = @($Overall[0] | Where-Object { $_ -like "${key}:*" })
                $pair | Should -HaveCount 1
                & $ReadQuartoParamValue $pair[0] | Should -BeTrue
            }
        }

        It 'switches none on in the report of a class or range' {
            foreach ($call in $Others) {
                @($call | Where-Object { $_ -match '^include\w+(Table|Figure):' -and (& $ReadQuartoParamValue $_) }) |
                    Should -BeNullOrEmpty -Because 'the dataset of a class or range holds no table beyond those its report prints'
                $call | Should -Contain 'includeSsiRateTable:false' -Because 'the edition preset keeps the table off that the call switches on'
            }
        }

        It 'switches the disabled element off in every report' {
            foreach ($call in $Calls) {
                $call | Should -Contain 'includeRiskDensityRateTable:false'
            }
        }
    }

    Context 'An edition set build with a DOI for each report' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-set-dois'
            # One edition has none, which the call has to say.
            $script:Dois = [ordered]@{}
            foreach ($slug in $script:PublishedEditionSlugs) { $Dois[$slug] = "10.5281/zenodo.$($Dois.Count + 1)" }
            $Dois['28-31-weeks'] = ''
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', $Out, '-JsonReport',
                '-CitationEdition', 'January 2027', '-CitationYear', '2027',
                '-EditionCitationDoi', (($Dois.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ',')
            ) $null
        }

        It 'hands every render the edition''s label and its year of publication' {
            $calls = & $CallGroups $QuartoLog 'render'
            $calls.Count | Should -Be $script:PublishedEditionSlugs.Count
            foreach ($call in $calls) {
                $call | Should -Contain 'citationEdition:''January 2027'''
                $call | Should -Contain 'citationYear:2027'
            }
        }

        It 'hands each render its own DOI, and none to the edition without one' {
            $Result.Exit | Should -Be 0
            $calls = & $CallGroups $QuartoLog 'render'
            $calls.Count | Should -Be $script:PublishedEditionSlugs.Count
            foreach ($call in $calls) {
                $outName = $call[$call.IndexOf('-o') + 1]
                $slug = @($script:ClassEditionSlugs | Where-Object { $outName -like "*.$_.en.pdf" }) + 'overall' | Select-Object -First 1
                $printed = @($call | Where-Object { $_ -like 'citationDoi:*' } | ForEach-Object { & $ReadQuartoParamValue $_ })
                if ($Dois[$slug]) { $printed | Should -BeExactly $Dois[$slug] } else { $printed | Should -BeNullOrEmpty }
            }
        }

        It 'lists each DOI with its edition in the build report' {
            $report = & $ReadBuildReport $Out
            foreach ($slug in $script:PublishedEditionSlugs) {
                $report.editions.$slug.citationDoi | Should -BeExactly $Dois[$slug]
            }
        }
    }

    Context 'An edition set build with the unwithheld twins' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-set-twins'
            # A blank and an apostrophe, which the audit's command has to survive.
            $script:Twins = Join-Path $TestDrive "the audit's twins"
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', $Out, '-JsonReport', '-UnwithheldTwinDir', $Twins
            ) $null
            $script:Report = & $ReadBuildReport $Out
        }

        It 'asks the one import for a twin of every edition, in the folder named for them' {
            $Result.Exit | Should -Be 0
            $generation = @(& $CallGroups $RscriptLog '--vanilla' | Where-Object { $_ -like '*Generate-ReferenceData.R' })
            $generation | Should -HaveCount 1
            $specs = @(for ($i = 0; $i -lt $generation[0].Count; $i++) {
                if ($generation[0][$i] -eq '--unwithheld-twin') { $generation[0][$i + 1] }
            })
            @($specs | ForEach-Object { $_.Split('=')[0] }) | Should -BeExactly $script:PublishedEditionSlugs
            foreach ($spec in $specs) {
                $path = $spec -replace '^[^=]+=', ''
                Split-Path -Parent $path | Should -Be $Twins
                $path | Should -Match '\.UNWITHHELD-TWIN\.json$' -Because 'the name has to say what the file is wherever it is copied to'
            }
        }

        It 'keeps the twins out of the outputs, the output directory, and the renders' {
            $Report.status | Should -BeExactly 'success'
            @($Report.outputFilePaths) -match 'UNWITHHELD' | Should -BeNullOrEmpty -Because 'the outputs are what a build made for publication'
            @(Get-ChildItem -LiteralPath $Out -Recurse -File | Where-Object Name -Match 'UNWITHHELD') | Should -BeNullOrEmpty
            Get-Content -LiteralPath $QuartoLog -Raw | Should -Not -Match 'UNWITHHELD'
        }

        It 'names each twin in the build report as what it is' {
            $Report.unwithheldTwins.purpose | Should -Match 'Never publish or upload them'
            @($Report.unwithheldTwins.filePaths.PSObject.Properties.Name) | Should -BeExactly $script:PublishedEditionSlugs
            foreach ($path in $Report.unwithheldTwins.filePaths.PSObject.Properties.Value) {
                Test-Path -LiteralPath $path | Should -BeTrue
            }
        }

        It 'prints an audit command that reads each dataset beside its twin and writes into the twins'' folder' {
            $command = $Report.unwithheldTwins.auditCommand
            & $ChildText $Result.Lines | Should -Match ([regex]::Escape($command))
            $parsed = [System.Management.Automation.Language.Parser]::ParseInput($command, [ref]$null, [ref]$null)
            $words = @($parsed.Find({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true).CommandElements |
                ForEach-Object { if ($_ -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $_.Value } else { $_.Extent.Text } })
            Test-Path -LiteralPath $words[2] | Should -BeTrue -Because 'the command names the audit script'
            Test-Path -LiteralPath $words[$words.IndexOf('--identities') + 1] | Should -BeTrue
            $editions = @(for ($i = 0; $i -lt $words.Count; $i++) { if ($words[$i] -eq '--edition') { $words[$i + 1] } })
            $editions | Should -BeExactly @($script:PublishedEditionSlugs | ForEach-Object {
                "$_=$($Report.editions.$_.datasetFilePath),$($Report.unwithheldTwins.filePaths.$_)"
            })
            Split-Path -Parent $words[$words.IndexOf('--output') + 1] | Should -Be $Twins -Because 'the findings name withheld figures as the twins do'
        }
    }

    Context 'A folder for the twins that cannot be theirs' {
        It 'refuses <What> before any child runs' -ForEach @(
            @{ What = 'the output directory itself'; Folder = 'out-twins-refused'; Set = $true; Message = 'lies in the output directory' }
            @{ What = 'a folder within the output directory'; Folder = 'out-twins-refused/audit/twins'; Set = $true; Message = 'lies in the output directory' }
            @{ What = 'a folder for a build without a set'; Folder = 'twins'; Set = $false; Message = 'no other build writes any' }
            @{ What = 'a link into the output directory'; Folder = 'twins-link/audit'; Set = $true; Message = 'lies in the output directory' }
            @{ What = 'a link in the output directory that leads out of it'; Folder = 'out-twins-refused/leads-out'; Set = $true; Message = 'lies in the output directory' }
            @{ What = 'the path of a file'; Folder = 'twins-file'; Set = $true; Message = 'twins-file' }
            if ($IsWindows) {
                @{ What = 'a folder within the output directory whose path has another root'; Folder = 'out-twins-refused/spelled'; Set = $true; Message = 'lies in the output directory'; Prefix = '\\?\' }
            }
        ) {
            $link = Join-Path $TestDrive 'twins-link'
            if (-not (Test-Path -LiteralPath $link)) {
                $target = New-Item -ItemType Directory -Force -Path (Join-Path $TestDrive 'out-twins-refused/inner')
                # A symbolic link needs a privilege on Windows that a junction does without.
                $linkType = $IsWindows ? 'Junction' : 'SymbolicLink'
                New-Item -ItemType $linkType -Path $link -Target $target.FullName | Out-Null
                $elsewhere = New-Item -ItemType Directory -Path (Join-Path $TestDrive 'twins-elsewhere')
                New-Item -ItemType $linkType -Path (Join-Path $TestDrive 'out-twins-refused/leads-out') -Target $elsewhere.FullName | Out-Null
                Set-Content -LiteralPath (Join-Path $TestDrive 'twins-file') -Value 'no folder'
            }
            Remove-Item -LiteralPath $RscriptLog, $QuartoLog -ErrorAction SilentlyContinue
            $twinDir = "$Prefix$([System.IO.Path]::GetFullPath((Join-Path $TestDrive $Folder)))"
            $arguments = @('-Token', $SyntheticToken, '-OutputDir', (Join-Path $TestDrive 'out-twins-refused'), '-UnwithheldTwinDir', $twinDir)
            if ($Set) { $arguments += '-EditionSet' }
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 $arguments $null
            $result.Exit | Should -Not -Be 0
            & $ChildText $result.Lines | Should -Match ([regex]::Escape($Message))
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse
        }

        It 'previews a build whose folder does not exist yet, and makes none' {
            $twins = Join-Path $TestDrive 'twins-previewed'
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-WhatIf', '-OutputDir', (Join-Path $TestDrive 'out-previewed'),
                '-UnwithheldTwinDir', $twins) $null
            $result.Exit | Should -Be 0 -Because (& $ChildText $result.Lines)
            Test-Path -LiteralPath $twins | Should -BeFalse
        }

        It 'refuses an output directory at whose comma the audit would cut a path short' {
            Remove-Item -LiteralPath $RscriptLog, $QuartoLog -ErrorAction SilentlyContinue
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', (Join-Path $TestDrive 'out,comma'),
                '-UnwithheldTwinDir', (Join-Path $TestDrive 'twins')) $null
            $result.Exit | Should -Not -Be 0
            & $ChildText $result.Lines | Should -Match 'carries a comma'
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse
        }

        It 'names the twins that a stopped build left behind' {
            # The child writes the first twin and is then stopped, so it cannot clean up.
            $stubs = Join-Path $TestDrive 'stopped-stubs'
            Copy-Item -Recurse -LiteralPath $StubsDir -Destination $stubs
            @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
$dest = "$($args[[Array]::IndexOf($args, '--unwithheld-twin') + 1])" -replace '^[^=]+=', ''
Set-Content -LiteralPath $dest -Value 'twin'
exit 1
'@ | Set-Content -LiteralPath (Join-Path $stubs 'Rscript.ps1') -Encoding utf8NoBOM
            $result = & $InvokeBuilder $stubs $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', (Join-Path $TestDrive 'out-stopped'),
                '-UnwithheldTwinDir', (Join-Path $TestDrive 'twins-stopped')) $null
            $result.Exit | Should -Not -Be 0
            & $ChildText $result.Lines | Should -Match 'left files that hold withheld figures.*overall\.UNWITHHELD-TWIN\.json'
        }

        It 'takes a folder beside the output directory whose name begins like it' {
            $out = Join-Path $TestDrive 'out-twins'
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', $out, '-UnwithheldTwinDir', "$out-audit") $null
            $result.Exit | Should -Be 0
        }
    }

    Context 'A single report of a class or range' {
        BeforeAll {
            # Datasets as neoipcr stores them, each from its bounds, its departments, and how it was
            # calculated: one that an earlier release made from the class's patients alone has neither
            # a withheld index nor the record of a whole-range import.
            $generator = Join-Path $TestDrive 'make-bounded.R'
            @'
for (spec in strsplit(commandArgs(trailingOnly = TRUE), "|", fixed = TRUE)) {
  options <- as.list(as.integer(strsplit(spec[[2]], "-")[[1]]))
  if (length(options)) names(options) <- paste0(spec[[3]], c("_from", "_to"))
  metadata <- list(dataset_options = options)
  if (spec[[5]] == "twin") metadata$edition_withholding <- "unwithheld"
  if (length(options) && spec[[5]] != "earlier")
    metadata$effective_analysis_period_is_whole_range_import <- TRUE
  dataset <- list(n_departments = as.integer(spec[[4]]), metadata = metadata)
  if (spec[[5]] != "earlier") dataset$withheld <- data.frame(cell = integer())
  writeLines(jsonlite::serializeJSON(structure(
    dataset, class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))), spec[[1]])
}
'@ | Set-Content -LiteralPath $generator -Encoding utf8NoBOM
            $cases = @{
                Published = '500-999|birth_weight|5|withheld'
                Range     = '24-27|gestational_age|5|withheld'
                Other     = '500-1099|birth_weight|5|withheld'
                Earlier   = '500-999|birth_weight|5|earlier'
                Twin      = '500-999|birth_weight|5|twin'
                Few       = '500-999|birth_weight|4|withheld'
                Overall   = '||5|withheld'
            }
            $script:Bounded = @{}
            $specs = foreach ($name in $cases.Keys) {
                $Bounded[$name] = Join-Path $TestDrive "bounded-$name.json"
                "$($Bounded[$name])|$($cases[$name])"
            }
            & $RealRscript --vanilla $generator $specs
            if ($LASTEXITCODE -ne 0) { throw 'The bounded datasets could not be written.' }
            $script:RenderSingle = {
                param($Arguments, $Dataset, $Stubs = $StubsDir)
                Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
                $out = Join-Path $TestDrive "out-single-$([guid]::NewGuid().ToString('N'))"
                $result = & $InvokeBuilder $Stubs $QuartoLog $RscriptLog $Dataset ($Arguments + @('-OutputDir', $out, '-JsonReport')) $null
                $calls = @(& $CallGroups $QuartoLog 'render')
                [pscustomobject]@{
                    Exit = $result.Exit
                    Text = & $ChildText $result.Lines
                    Calls = $calls.Count
                    Words = $calls ? $calls[0] : @()
                    Output = $calls ? $calls[0][$calls[0].IndexOf('-o') + 1] : $null
                    Generation = @(& $CallGroups $RscriptLog '--vanilla' | Where-Object { $_ -like '*Generate-ReferenceData.R' })[0]
                    Report = & $ReadBuildReport $out
                    Datasets = & $DatasetsIn $out
                }
            }
        }

        It 'renders a stored dataset of a published class as the set does, and names it in the output' {
            $render = & $RenderSingle @('-DataFile', $Bounded.Published) $null
            $render.Exit | Should -Be 0
            $render.Calls | Should -Be 1
            $render.Output | Should -Match '_NeoIPC-Surveillance-Reference-Report\.500-999-g\.en\.pdf$'
            foreach ($key in (Get-NeoIPCReportPreset -PresetsFilePath $PresetsFile -Name 'class-range-edition').Keys) {
                $render.Words | Should -Contain "${key}:false"
            }
            $render.Text | Should -Not -Match 'Do not publish'
        }

        It 'renders one of the overall report as before' {
            $render = & $RenderSingle @('-DataFile', $Bounded.Overall, '-EnableElements', 'SecondaryBloodstreamInfectionRates') $null
            $render.Output | Should -Match '_NeoIPC-Surveillance-Reference-Report\.en\.pdf$'
            $render.Words | Should -Contain 'includeSecondaryBsiRateTable:true'
            @($render.Words) -like 'includeSsiRateTable:*' | Should -BeNullOrEmpty
        }

        It 'switches nothing on in it by <Arguments>, and says so' -ForEach @(
            @{ Arguments = @('-EnableElements', 'SecondaryBloodstreamInfectionRates') }
            @{ Arguments = @('-Preset', 'full') }
        ) {
            $render = & $RenderSingle (@('-DataFile', $Bounded.Published) + $Arguments) $null
            $render.Exit | Should -Be 0
            $render.Words | Should -Not -Contain 'includeSecondaryBsiRateTable:true'
            $render.Text | Should -Match 'no table that -EnableElements or -Preset switches on is added to it'
        }

        It 'says that <What> is not for publication, in its name and the build report too' -ForEach @(
            @{ What = 'a stored dataset with bounds of its own'; Dataset = 'Other'; Arguments = @() }
            @{ What = 'a stored class dataset without any withholding'; Dataset = 'Earlier'; Arguments = @() }
            @{ What = 'an online build with bounds of its own'; Dataset = 'Other'; Arguments = @('-BirthWeightFrom', '500', '-BirthWeightTo', '1099') }
        ) {
            $render = if ($Arguments) {
                & $RenderSingle (@('-Token', $SyntheticToken, '-OutputFormats', 'pdf') + $Arguments) $Bounded[$Dataset]
            } else {
                & $RenderSingle @('-DataFile', $Bounded[$Dataset]) $null
            }
            $render.Exit | Should -Be 0
            $render.Output | Should -Match '_NeoIPC-Surveillance-Reference-Report\.NOT-FOR-PUBLICATION\.en\.pdf$'
            $render.Words | Should -Contain 'includeSsiRateTable:false' -Because 'its dataset lacks the same tables'
            [regex]::Matches($render.Text, 'Do not publish this report or its dataset').Count |
                Should -Be 2 -Because 'the caution stands before the render and again below the list of outputs'
            $render.Report.notForPublication | Should -Match 'Do not publish this report or its dataset'
            if ($Arguments) {
                $render.Generation[$render.Generation.IndexOf('--file') + 1] | Should -Match '\.NOT-FOR-PUBLICATION\.json$'
                & $ReadQuartoParamValue @($render.Words | Where-Object { $_ -like 'referenceDataFile:*' })[0] |
                    Should -Match '\.NOT-FOR-PUBLICATION\.json$' -Because 'however many departments contribute, its dataset never loses the mark'
            }
        }

        It 'builds the <Slug> report online with the bounds handed to the data step, and names it' -ForEach @(
            @{ Slug = '500-999-g'; Dataset = 'Published'; Bounds = @{ BirthWeightFrom = '500'; BirthWeightTo = '999' } }
            @{ Slug = '24-27-weeks'; Dataset = 'Range'; Bounds = @{ GestationWeeksFrom = '24'; GestationWeeksTo = '27' } }
        ) {
            $arguments = @('-Token', $SyntheticToken) + @($Bounds.Keys | ForEach-Object { "-$_"; $Bounds[$_] })
            $render = & $RenderSingle $arguments $Bounded[$Dataset]
            $render.Exit | Should -Be 0
            $render.Words | Should -Contain 'includeSsiRateTable:false'
            foreach ($name in $Bounds.Keys) {
                $option = "--$($name.Substring(0, 1).ToLowerInvariant())$($name.Substring(1))"
                $render.Generation[$render.Generation.IndexOf($option) + 1] | Should -BeExactly $Bounds[$name]
            }
            $render.Generation[$render.Generation.IndexOf('--file') + 1] | Should -Match "_NeoIPC-Surveillance-Reference-Report\.$Slug\.NOT-FOR-PUBLICATION\.json$" -Because 'the dataset is marked until its departments are counted'
            & $ReadQuartoParamValue @($render.Words | Where-Object { $_ -like 'referenceDataFile:*' })[0] |
                Should -Match "_NeoIPC-Surveillance-Reference-Report\.$Slug\.json$"
            $render.Output | Should -Match "_NeoIPC-Surveillance-Reference-Report\.$Slug\.en\.pdf$"
            $render.Text | Should -Not -Match 'Do not publish'
            $render.Report.PSObject.Properties.Name | Should -Not -Contain 'notForPublication'
        }

        It 'stops where the dataset is that of <Dataset> and not the one asked for' -ForEach @(
            @{ Dataset = 'Overall'; Weeks = '24', '27' }
            @{ Dataset = 'Published'; Weeks = '24', '27' }
            @{ Dataset = 'Other'; Weeks = '24', '27' }
            @{ Dataset = 'Range'; Weeks = '24', '28' }
        ) {
            $render = & $RenderSingle @('-Token', $SyntheticToken, '-GestationWeeksFrom', $Weeks[0], '-GestationWeeksTo', $Weeks[1]) $Bounded[$Dataset]
            $render.Exit | Should -Not -Be 0
            $render.Calls | Should -Be 0
            $render.Text | Should -Match 'not the one asked for'
            $render.Datasets | Should -HaveCount 1
            $render.Datasets | Should -Match '\.NOT-FOR-PUBLICATION\.json$'
        }

        It 'stops an online build of <What> below the floor, and leaves its dataset marked' -ForEach @(
            @{ What = 'a class'; Arguments = @('-BirthWeightFrom', '500', '-BirthWeightTo', '999'); Format = 'pdf' }
            @{ What = 'a class whose dataset alone is asked for'; Arguments = @('-BirthWeightFrom', '500', '-BirthWeightTo', '999'); Format = 'json' }
            @{ What = 'the overall report'; Arguments = @(); Format = 'pdf' }
        ) {
            $render = & $RenderSingle (@('-Token', $SyntheticToken, '-OutputFormats', $Format) + $Arguments) $Bounded.Few
            $render.Exit | Should -Not -Be 0
            $render.Calls | Should -Be 0
            $render.Report.status | Should -BeExactly 'cancelled'
            $render.Report.notForPublication | Should -Match 'do not publish the dataset'
            @($render.Report.outputFilePaths) | Should -BeNullOrEmpty
            $render.Datasets | Should -HaveCount 1
            $render.Datasets | Should -Match '\.NOT-FOR-PUBLICATION\.json$'
            $render.Report.generatedDataFile.filePath | Should -Be $render.Datasets
            $render.Text | Should -Match "datasets that are none of its outputs\. [^:]*: $([regex]::Escape($render.Datasets))"
            @($render.Report.leftBehind) | Should -BeExactly $render.Datasets
        }

        It 'names the dataset that nobody asked for where the render fails' {
            $render = & $RenderSingle @('-Token', $SyntheticToken) $Bounded.Overall (& $StubsEnding 'quarto.ps1' 'exit 1')
            $render.Exit | Should -Not -Be 0
            $render.Report.status | Should -BeExactly 'failed'
            $render.Datasets | Should -HaveCount 1
            $render.Datasets | Should -Match '_NeoIPC-Surveillance-Reference-Report\.json$'
            $render.Text | Should -Match "datasets that are none of its outputs\. [^:]*: $([regex]::Escape($render.Datasets))"
            @($render.Report.leftBehind) | Should -BeExactly $render.Datasets
        }

        It 'never names the caller''s own file as one to delete, whatever ends the build' {
            foreach ($own in @{ Dataset = 'Other'; Stubs = & $StubsEnding 'quarto.ps1' 'exit 1' }, @{ Dataset = 'Few'; Stubs = $StubsDir }) {
                $file = Join-Path $TestDrive "own-$($own.Dataset).NOT-FOR-PUBLICATION.json"
                Copy-Item -LiteralPath $Bounded[$own.Dataset] -Destination $file
                $render = & $RenderSingle @('-DataFile', $file) $null $own.Stubs
                $render.Exit | Should -Not -Be 0
                # With the path, since the error of a failed build quotes the build's own source.
                $render.Text | Should -Not -Match "looked at them: [^']*$([regex]::Escape($file))"
                $render.Report.PSObject.Properties.Name | Should -Not -Contain 'leftBehind'
                Test-Path -LiteralPath $file | Should -BeTrue
            }
        }

        It 'gives a dataset that is asked for the name of its report' {
            $render = & $RenderSingle @('-Token', $SyntheticToken, '-OutputFormats', 'json', '-BirthWeightFrom', '500', '-BirthWeightTo', '999') $Bounded.Published
            $render.Exit | Should -Be 0
            $render.Datasets | Should -HaveCount 1
            $render.Datasets | Should -Match '_NeoIPC-Surveillance-Reference-Report\.500-999-g\.json$'
            @($render.Report.outputFilePaths) | Should -Contain $render.Datasets
            $render.Report.generatedDataFile.filePath | Should -Be $render.Datasets
        }

        It 'renders nothing from an unwithheld twin, whatever tables are switched off' {
            $render = & $RenderSingle @('-DataFile', $Bounded.Twin, '-DisableElements', 'NosocomialInfections') $null
            $render.Exit | Should -Not -Be 0
            $render.Calls | Should -Be 0
            $render.Text | Should -Match 'is an unwithheld twin'
        }

        It 'names the previewed report by the bounds of the call: <Bounds>' -ForEach @(
            @{ Bounds = @('-BirthWeightFrom', '500'); Name = '.NOT-FOR-PUBLICATION' }
            @{ Bounds = @('-BirthWeightFrom', '500', '-BirthWeightTo', '999', '-GestationWeeksFrom', '24'); Name = '.NOT-FOR-PUBLICATION' }
            @{ Bounds = @('-BirthWeightFrom', '500', '-BirthWeightTo', '999'); Name = '.500-999-g' }
        ) {
            $render = & $RenderSingle (@('-Token', $SyntheticToken, '-WhatIf') + $Bounds) $null
            $render.Exit | Should -Be 0
            $render.Text | Should -Match "Reference-Report$([regex]::Escape($Name))\.en\.pdf"
        }
    }

    Context 'One render of a set declined at the prompt' {
        It 'records which report was skipped' {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $out = Join-Path $TestDrive 'out-set-render-declined'
            $result = & $InvokeBuilderAnsweredHost $StubsDir $QuartoLog $RscriptLog $Dataset5 (
                "& $(& $Quote $BuilderPath) -Token $SyntheticToken -EditionSet -OutputDir $(& $Quote $out) -Confirm -JsonReport"
            ) @('(24-27-weeks edition)')
            @($result.Prompts | Where-Object { $_ -like 'no msg:*' }) | Should -HaveCount 1
            @($result.Prompts) -match 'NOT-FOR-PUBLICATION' | Should -BeNullOrEmpty -Because 'the datasets take their reports'' names without a further question'
            $report = & $ReadBuildReport $out
            $report.status | Should -BeExactly 'success'
            @($report.skippedLocales) | Should -HaveCount 1
            $report.skippedLocales[0].edition | Should -BeExactly '24-27-weeks'
            @(& $CallGroups $QuartoLog 'render') | Should -HaveCount 4
        }
    }

    Context 'The generation of the data declined at the prompt' {
        It 'ends the build before any render and names no dataset' {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $out = Join-Path $TestDrive 'out-generation-declined'
            $result = & $InvokeBuilderAnsweredHost $StubsDir $QuartoLog $RscriptLog $Dataset5 (
                "& $(& $Quote $BuilderPath) -Token $SyntheticToken -EditionSet -OutputDir $(& $Quote $out) -Confirm -JsonReport"
            ) @('Generate reference data JSON')
            @($result.Prompts | Where-Object { $_ -like 'no msg:*' }) | Should -HaveCount 1
            @($result.Prompts | Where-Object { $_ -like '*Render pdf*' }) | Should -BeNullOrEmpty
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse
            $report = & $ReadBuildReport $out
            $report.status | Should -BeExactly 'cancelled'
            $report.PSObject.Properties.Name | Should -Not -Contain 'editions'
        }
    }

    Context 'A build of review copies' {
        It 'marks <What> in its parameters, its file names, and its build report' -ForEach @(
            @{ What = 'the report of a stored dataset'; Count = 1; Arguments = { @('-DataFile', $Dataset5) } }
            @{ What = 'every report and dataset of a set'; Count = 5; Arguments = { @('-Token', $SyntheticToken, '-EditionSet') } }
        ) {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $out = Join-Path $TestDrive "out-review-$Count"
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 (@(
                    '-OutputDir', $out, '-JsonReport', '-ReviewCopy',
                    '-ReviewCopyNote', "The final report's period: to 31 December 2026.") + (& $Arguments)) $null
            $result.Exit | Should -Be 0 -Because (& $ChildText $result.Lines)
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -ceq 'reviewCopy:true' }).Count | Should -Be $Count
            $notes = @($params | Where-Object { $_ -like 'reviewCopyNote:*' })
            $notes.Count | Should -Be $Count
            & $ReadQuartoParamValue $notes[0] | Should -BeExactly "The final report's period: to 31 December 2026."
            $rendered = @(Get-Content -LiteralPath $QuartoLog | Where-Object { $_ -like '*.pdf' })
            $rendered.Count | Should -Be $Count
            $rendered | Should -MatchExactly 'Reference-Report\.REVIEW-COPY\.(.+\.)?en\.pdf$'
            $files = @(Get-ChildItem -LiteralPath $out -File)
            $files.Name | Should -MatchExactly 'Reference-Report\.REVIEW-COPY[.-]'
            # Every report of the build names the day in the names of the files.
            $days = @($params | Where-Object { $_ -like 'reviewCopyDate:*' } | ForEach-Object { & $ReadQuartoParamValue $_ })
            $days.Count | Should -Be $Count
            $files.Name | ForEach-Object { $_.Substring(0, 10) } | Should -BeIn $days
            @($days | Select-Object -Unique).Count | Should -Be 1
            $report = $files | Where-Object Name -Like '*-Build.json' | Get-Content -Raw | ConvertFrom-Json
            $report.reviewCopy | Should -BeTrue
        }

        It 'marks nothing in any other build' {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $out = Join-Path $TestDrive 'out-no-review'
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @(
                '-DataFile', $Dataset5, '-OutputDir', $out, '-JsonReport')
            $result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            $params | Should -Contain 'reviewCopy:false'
            @($params | Where-Object { $_ -match '^reviewCopy(Note|Date):' }).Count | Should -Be 0
            Get-Content -LiteralPath $QuartoLog -Raw | Should -Not -Match 'REVIEW-COPY'
            $file = Get-ChildItem -LiteralPath $out -File
            $file.Name | Should -Match 'Reference-Report-Build\.json$'
            ($file | Get-Content -Raw | ConvertFrom-Json).PSObject.Properties.Name | Should -Not -Contain 'reviewCopy'
        }

        It 'refuses <What> before any child runs' -ForEach @(
            @{ What = 'a DOI'; Arguments = @('-ReviewCopy', '-CitationDoi', '10.5281/zenodo.1'); Message = 'cannot be combined with -CitationDoi' }
            @{ What = 'the DOIs of a set'; Arguments = @('-ReviewCopy', '-EditionSet', '-EditionCitationDoi', 'overall=10.5281/zenodo.1,500-999-g=,1000-1499-g=,24-27-weeks=,28-31-weeks='); Message = 'cannot be combined with -EditionCitationDoi' }
            @{ What = 'the label and the year of a citation'; Arguments = @('-ReviewCopy', '-CitationEdition', 'January 2027', '-CitationYear', '2027'); Message = 'cannot be combined with -CitationEdition, -CitationYear' }
            @{ What = 'the note of a review copy without one'; Arguments = @('-ReviewCopyNote', 'Text.'); Message = 'does not make without -ReviewCopy' }
            @{ What = 'an empty note'; Arguments = @('-ReviewCopy', '-ReviewCopyNote', ' '); Message = 'ReviewCopyNote' }
            @{ What = 'a note of two lines'; Arguments = @('-ReviewCopy', '-ReviewCopyNote', "One.`nTwo."); Message = 'as one paragraph without a line break' }
            @{ What = 'a note with a line break at its end'; Arguments = @('-ReviewCopy', '-ReviewCopyNote', "One.`r`n"); Message = 'as one paragraph without a line break' }
        ) {
            Remove-Item -LiteralPath $RscriptLog, $QuartoLog -ErrorAction SilentlyContinue
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 (@(
                '-Token', $SyntheticToken, '-OutputDir', (Join-Path $TestDrive 'out-review-refused')) + $Arguments) $null
            $result.Exit | Should -Not -Be 0
            & $ChildText $result.Lines | Should -Match ([regex]::Escape($Message))
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse
        }
    }

    Context 'A DOI given in the wrong place, or a value that cannot be right' {
        It 'refuses <What> before any child runs' -ForEach @(
            @{ What = 'a year of publication with two digits'; Arguments = @('-CitationYear', '27'); Message = 'CitationYear' }
            @{ What = 'one DOI for the whole set'; Arguments = @('-EditionSet', '-CitationDoi', '10.5281/zenodo.1'); Message = 'all five reports' }
            @{ What = 'the DOIs of a set for a single report'; Arguments = @('-EditionCitationDoi', 'overall=10.5281/zenodo.1'); Message = 'takes its own with -CitationDoi' }
            @{ What = 'a set whose list leaves editions out'; Arguments = @('-EditionSet', '-EditionCitationDoi', 'overall=10.5281/zenodo.1'); Message = 'No DOI is given for' }
            @{ What = 'the empty list of a variable that is not set'; Arguments = @('-EditionSet', '-EditionCitationDoi', ''); Message = 'EditionCitationDoi' }
            @{ What = 'an empty folder for the twins'; Arguments = @('-EditionSet', '-UnwithheldTwinDir', ''); Message = 'UnwithheldTwinDir' }
        ) {
            Remove-Item -LiteralPath $RscriptLog, $QuartoLog -ErrorAction SilentlyContinue
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 (@(
                '-Token', $SyntheticToken, '-OutputDir', (Join-Path $TestDrive 'out-doi-refused')) + $Arguments) $null
            $result.Exit | Should -Not -Be 0
            & $ChildText $result.Lines | Should -Match ([regex]::Escape($Message))
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse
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
                '-UnwithheldTwinDir', (Join-Path $TestDrive 'twins-set-floor'),
                '-ReportingPeriodFrom', '2024-01-01', '-ReportingPeriodTo', '2026-10-31'
            ) $map
            $script:Report = & $ReadBuildReport $Out
        }

        It 'renders it all the same, and says before the renders and at the end that it is not for publication' {
            $Result.Exit | Should -Be 0
            & $CallGroups $QuartoLog 'render' | Should -HaveCount $script:PublishedEditionSlugs.Count -Because 'a rehearsal looks at every report of the set'
            $text = & $ChildText $Result.Lines
            [regex]::Matches($text, 'contribute to the 28-31-weeks edition \(found 4\)\. No Reference Report is published from so few').Count | Should -Be 2
        }

        It 'says so in the names of the report and of its dataset, and in no other name' {
            $marked = '_NeoIPC-Surveillance-Reference-Report\.28-31-weeks\.NOT-FOR-PUBLICATION\.'
            $calls = & $CallGroups $QuartoLog 'render'
            $render = @($calls | Where-Object { $_[$_.IndexOf('-o') + 1] -match $marked })
            $render | Should -HaveCount 1
            & $ReadQuartoParamValue @($render[0] | Where-Object { $_ -like 'referenceDataFile:*' })[0] |
                Should -Match "${marked}json$" -Because 'the report renders from the dataset under its new name'
            @(Get-ChildItem -LiteralPath $Out -File | Where-Object Name -Match '28-31-weeks').Name |
                Should -Match "${marked}json$" -Because 'no copy of the dataset is left under the published name'
            @($Report.outputFilePaths) -match 'NOT-FOR-PUBLICATION' | Should -HaveCount 2
            foreach ($slug in $script:PublishedEditionSlugs | Where-Object { $_ -ne '28-31-weeks' }) {
                $Report.editions.$slug.datasetFilePath | Should -Not -Match 'NOT-FOR-PUBLICATION'
                Test-Path -LiteralPath $Report.editions.$slug.datasetFilePath | Should -BeTrue
            }
        }

        It 'records the count and the reason in the build report' {
            $Report.status | Should -BeExactly 'success'
            $Report.editions.'28-31-weeks'.contributingDepartments | Should -Be 4
            $Report.editions.'28-31-weeks'.notForPublication | Should -Match 'Do not publish this report or its dataset'
            Test-Path -LiteralPath $Report.editions.'28-31-weeks'.datasetFilePath | Should -BeTrue
            $Report.editions.overall.contributingDepartments | Should -Be 5 -Because 'the sound overall count stands beside the one that fell below the floor'
            $Report.editions.overall.PSObject.Properties.Name | Should -Not -Contain 'notForPublication'
        }

        It 'leaves it out of the audit, which reads the reports that are published together' {
            $Report.unwithheldTwins.auditCommand | Should -Not -Match '28-31-weeks='
            [regex]::Matches($Report.unwithheldTwins.auditCommand, '--edition ').Count | Should -Be 4
            $Report.unwithheldTwins.filePaths.'28-31-weeks' | Should -Not -BeNullOrEmpty -Because 'its twin was written and holds withheld figures like the others'
        }
    }

    Context 'The archive of the patients'' records' {
        BeforeAll {
            $script:BuildWithBackup = {
                param([string]$Name, [string]$MoreArguments, [string]$HiddenAnswer = 'a password for the test')
                Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
                $out = Join-Path $TestDrive $Name
                $result = & $InvokeBuilderAnsweredHost $StubsDir $QuartoLog $RscriptLog $Dataset5 (
                    "& $(& $Quote $BuilderPath) -Token $SyntheticToken -OutputDir $(& $Quote $out) -BackupDataset -JsonReport $MoreArguments"
                ) @() $HiddenAnswer
                [pscustomobject]@{ Out = $out; Result = $result; Report = (Test-Path -LiteralPath $out) ? (& $ReadBuildReport $out) : $null }
            }
        }

        It 'goes into <What>, and never among the outputs' -ForEach @(
            @{ What = 'the folder named for it'; Folder = 'archive'; Arguments = "-EditionSet -UnwithheldTwinDir 'TESTDRIVE/twins-backup' -BackupDir 'TESTDRIVE/archive'" }
            @{ What = 'the twins'' folder without one'; Folder = 'twins-backup-alone'; Arguments = "-EditionSet -UnwithheldTwinDir 'TESTDRIVE/twins-backup-alone'" }
            @{ What = 'the folder named for it by a single build'; Folder = 'archive-single'; Arguments = "-BackupDir 'TESTDRIVE/archive-single'" }
        ) {
            $build = & $BuildWithBackup "out-backup-$Folder" ($Arguments -replace 'TESTDRIVE', "$TestDrive")
            $build.Result.Thrown | Should -BeNullOrEmpty
            $build.Result.Errors | Should -BeNullOrEmpty
            $build.Report.status | Should -BeExactly 'success'
            $archive = @(Get-ChildItem -LiteralPath (Join-Path $TestDrive $Folder) -Filter '*.dataset.json.7z')
            $archive | Should -HaveCount 1
            $build.Report.backup.filePath | Should -Be $archive[0].FullName
            @($build.Report.outputFilePaths) -match '\.7z$' | Should -BeNullOrEmpty
            @(Get-ChildItem -LiteralPath $build.Out -Recurse -Filter '*.7z') | Should -BeNullOrEmpty
            @($build.Result.Notices) -like "*'$($archive[0].FullName)'. Never publish it." |
                Should -HaveCount 1 -Because 'the build ends by naming the file with every patient''s records'
        }

        It 'asks for the password although the caller''s environment carries one, and gives the typed answer to the data child' {
            # As the builder's help says: it clears any value the environment already carried before
            # asking, so an ambient one never stands in for the typed one, and the caller's own value
            # stands again after the build.
            $seenLog = Join-Path $TestDrive 'backup-password-seen-by-child.txt'
            $prior = [Environment]::GetEnvironmentVariable('NEOIPC_BACKUP_PASSWORD', 'Process')
            try {
                [Environment]::SetEnvironmentVariable('NEOIPC_BACKUP_PASSWORD', 'an-ambient-value', 'Process')
                ${env:NEOIPC_FAKE_RSCRIPT_BACKUP_LOG} = $seenLog
                ${env:NEOIPC_FAKE_RSCRIPT_BACKUP_EXPECT} = 'the-typed-answer'
                $build = & $BuildWithBackup 'out-backup-typed-past-ambient' "-BackupDir '$TestDrive/archive-typed-past-ambient'" 'the-typed-answer'
                $build.Result.Thrown | Should -BeNullOrEmpty
                $build.Result.Errors | Should -BeNullOrEmpty
                $build.Report.status | Should -BeExactly 'success'
                # Counted with -ceq, not -Contain: a prompt whose text drifted in case is no longer
                # the prompt this test holds.
                @($build.Result.HiddenPrompts | Where-Object { $_ -ceq 'Backup password' }).Count | Should -BeGreaterThan 0 -Because 'the prompt must come although the caller''s environment carried a value'
                (Get-Content -LiteralPath $seenLog -First 1) | Should -BeExactly 'expected' -Because 'the data child must run on the typed answer, not on the ambient value nor on nothing'
                [Environment]::GetEnvironmentVariable('NEOIPC_BACKUP_PASSWORD', 'Process') | Should -BeExactly 'an-ambient-value' -Because 'the caller''s own value must stand again after the build'
            } finally {
                foreach ($name in 'NEOIPC_FAKE_RSCRIPT_BACKUP_LOG', 'NEOIPC_FAKE_RSCRIPT_BACKUP_EXPECT') {
                    [Environment]::SetEnvironmentVariable($name, [NullString]::Value, 'Process')
                }
                if ($null -eq $prior) { [Environment]::SetEnvironmentVariable('NEOIPC_BACKUP_PASSWORD', [NullString]::Value, 'Process') }
                else { [Environment]::SetEnvironmentVariable('NEOIPC_BACKUP_PASSWORD', $prior, 'Process') }
            }
        }

        It 'refuses <What> for its password before any child runs' -ForEach @(
            @{ What = 'an empty answer'; Answer = ''; Message = 'needs a password.' }
            @{ What = 'an answer of blanks'; Answer = " `t "; Message = 'needs a password.' }
            if ($IsWindows) {
                @{ What = 'an answer with a quotation mark'; Answer = 'typed"here'; Message = 'cannot contain a quotation mark (")' }
                @{ What = 'an answer with a percent sign'; Answer = 'typed%here'; Message = 'a percent sign (%)' }
                @{ What = 'an answer with a line break'; Answer = "typed`r`nhere"; Message = 'or a line break' }
                @{ What = 'an answer that ends in a backslash'; Answer = 'typedhere\'; Message = 'or end in a backslash (\)' }
            }
        ) {
            $build = & $BuildWithBackup 'out-no-password' "-BackupDir '$TestDrive/archive-no-password'" $Answer
            $build.Result.Thrown | Should -Match ([regex]::Escape($Message))
            $build.Result.Thrown | Should -Not -Match 'typed'
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse
        }

        It 'refuses <What> before any child runs' -ForEach @(
            @{ What = 'a set without a folder for it'; Arguments = @('-EditionSet', '-BackupDataset'); Message = 'Name a folder for the archive with -BackupDir' }
            @{ What = 'a single build without a folder for it'; Arguments = @('-BackupDataset'); Message = 'Name a folder for the archive with -BackupDir' }
            @{ What = 'a folder in the output directory'; Arguments = @('-BackupDataset', '-BackupDir', 'TESTDRIVE/out-backup-refused/archive'); Message = 'lies in the output directory' }
            @{ What = 'a folder without an archive'; Arguments = @('-BackupDir', 'TESTDRIVE/archive'); Message = 'which this build does not write' }
            if ($IsWindows) {
                @{ What = 'a folder whose path has two percent signs'; Arguments = @('-BackupDataset', '-BackupDir', 'TESTDRIVE/NeoIPC%20Backup%202026'); Message = 'Name another folder with -BackupDir' }
                @{ What = 'a folder in the output directory whose path has another root'; Arguments = @('-BackupDataset', '-BackupDir', '\\?\TESTDRIVE\out-backup-refused\spelled'); Message = 'lies in the output directory' }
            }
        ) {
            Remove-Item -LiteralPath $RscriptLog, $QuartoLog -ErrorAction SilentlyContinue
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 (@(
                '-Token', $SyntheticToken, '-OutputDir', (Join-Path $TestDrive 'out-backup-refused')
            ) + @($Arguments -replace 'TESTDRIVE', "$TestDrive")) $null
            $result.Exit | Should -Not -Be 0
            & $ChildText $result.Lines | Should -Match ([regex]::Escape($Message))
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse
        }
    }

    Context 'The folders of a build named as a caller types them' {
        It 'writes into folders <What>, and reads the exceptions from there' -ForEach @(
            @{ What = 'relative to the caller''s location'; Typed = 'here/'; Folder = 'caller/here' }
            @{ What = 'in the home folder'; Typed = '~/'; Folder = 'home' }
            @{ What = 'on a drive of PowerShell''s own'; Typed = 'Own:/'; Folder = 'drive' }
        ) {
            # The runspace shares .NET's current directory with this process, so a path that is
            # resolved against that one lands outside the test's folders.
            foreach ($name in 'caller', 'home', 'drive') {
                New-Item -ItemType Directory -Force -Path (Join-Path $TestDrive "typed/$name") | Out-Null
            }
            $root = (Resolve-Path -LiteralPath (Join-Path $TestDrive 'typed')).ProviderPath
            $folder = Join-Path $root $Folder
            $exceptions = Join-Path (New-Item -ItemType Directory -Force -Path $folder).FullName 'exceptions.csv'
            Set-Content -LiteralPath $exceptions -Value 'no list' -Encoding utf8NoBOM
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $result = & $InvokeBuilderAnsweredHost $StubsDir $QuartoLog $RscriptLog $Dataset5 (@(
                "(Get-PSProvider -PSProvider FileSystem).Home = $(& $Quote (Join-Path $root 'home'))"
                "New-PSDrive -Name Own -PSProvider FileSystem -Root $(& $Quote (Join-Path $root 'drive')) | Out-Null"
                "Set-Location -LiteralPath $(& $Quote (Join-Path $root 'caller'))"
                "& $(& $Quote $BuilderPath) -Token $SyntheticToken -EditionSet -BackupDataset -JsonReport -OutputDir '${Typed}out' -UnwithheldTwinDir '${Typed}twins' -BackupDir '${Typed}archive' -ValidationExceptionFile '${Typed}exceptions.csv'"
            ) -join "`n") @()
            $result.Thrown | Should -BeNullOrEmpty
            $result.Errors | Should -BeNullOrEmpty
            $rArgs = @(Get-Content -LiteralPath $RscriptLog)
            $rArgs | Should -Contain '--validationExceptionFile'
            $rArgs[$rArgs.IndexOf('--validationExceptionFile') + 1] | Should -Be $exceptions
            (& $ReadBuildReport (Join-Path $folder 'out')).status | Should -BeExactly 'success'
            @(Get-ChildItem -LiteralPath (Join-Path $folder 'twins') -File) | Should -HaveCount $script:PublishedEditionSlugs.Count
            @(Get-ChildItem -LiteralPath (Join-Path $folder 'archive') -File) | Should -HaveCount 1
        }

        It 'refuses a path of another provider for the archive before any child runs' {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-OutputDir', (Join-Path $TestDrive 'out-provider'), '-BackupDataset', '-BackupDir', 'Env:/archive') $null
            $result.Exit | Should -Not -Be 0
            & $ChildText $result.Lines | Should -Match 'not in the file system'
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse
        }

        It 'refuses a missing file of exceptions before any child runs' {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-OutputDir', (Join-Path $TestDrive 'out-exceptions'), '-ValidationExceptionFile', 'no-such-list.csv') $null
            $result.Exit | Should -Not -Be 0
            & $ChildText $result.Lines | Should -Match 'Validation exception file not found: no-such-list\.csv'
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse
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
                '-UnwithheldTwinDir', (Join-Path $TestDrive 'twins-overall-floor'),
                '-ReportingPeriodFrom', '2024-01-01', '-ReportingPeriodTo', '2026-10-31'
            ) $map
        }

        It 'asks for no audit, and names the datasets and the twins as left behind' {
            $report = & $ReadBuildReport $Out
            $text = & $ChildText $Result.Lines
            $text | Should -Not -Match 'Audit-WithheldRecoveries'
            $report.PSObject.Properties.Name | Should -Not -Contain 'unwithheldTwins'
            $left = @(& $DatasetsIn $Out) + @((Get-ChildItem -LiteralPath (Join-Path $TestDrive 'twins-overall-floor') -File).FullName)
            $left | Should -HaveCount (2 * $script:PublishedEditionSlugs.Count)
            @($report.leftBehind | Sort-Object) | Should -BeExactly @($left | Sort-Object)
            foreach ($file in $left) { $text | Should -Match ([regex]::Escape($file)) }
        }

        It 'never reaches the render' {
            $Result.Exit | Should -Be 1
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse -Because 'the overall floor keeps its hard stop in a set build: nothing publishes without the overall reference'
            # The exit code alone would also follow a build that never got to
            # the floor at all, a parameter-binding failure included; only the
            # floor's own warning can be what stopped this build.
            @((& $ChildText $Result.Lines) | Where-Object { $_ -match 'renders no Reference Report' }) |
                Should -Not -BeNullOrEmpty -Because 'the build ends on the overall floor warning, not on an earlier failure that merely exits non-zero'
        }

        It 'records every edition''s count in the cancelled build report' {
            $report = & $ReadBuildReport $Out
            $report.status | Should -BeExactly 'cancelled'
            $report.editions.overall.notForPublication | Should -Match 'do not publish the dataset'
            $report.editions.overall.contributingDepartments | Should -Be 4 -Because 'the overall count that cancelled the build stands in the report the operator reads'
            foreach ($slug in $script:ClassEditionSlugs) {
                $report.editions.$slug.contributingDepartments |
                    Should -Be 5 -Because 'the counts read before the cancellation stay in the report, so the operator sees which class editions were sound'
            }
        }

        It 'leaves every dataset marked as not for publication' {
            $datasets = @(Get-ChildItem -LiteralPath $Out -File -Filter '*.json' | Where-Object Name -NotLike '*-Build.json').FullName
            $datasets | Should -HaveCount $script:PublishedEditionSlugs.Count
            $datasets | Should -Match '\.NOT-FOR-PUBLICATION\.json$'
            $report = & $ReadBuildReport $Out
            @($report.editions.PSObject.Properties.Value.datasetFilePath | Sort-Object) | Should -BeExactly @($datasets | Sort-Object)
        }
    }

    Context 'An edition set build that ends between the writing of its datasets and the renders' {
        It 'leaves every dataset marked, and names it, where <What>' -ForEach @(
            @{ What = 'the data step is stopped'; Ending = 'exit 1'; Broken = $null }
            @{ What = 'the departments of one dataset cannot be read'; Ending = 'exit 0'; Broken = '1000-1499-g' }
        ) {
            $stubs = & $StubsEnding 'Rscript.ps1' $Ending
            $map = $null
            if ($Broken) {
                $noDataset = Join-Path $TestDrive 'no-dataset.json'
                'not json at all' | Set-Content -LiteralPath $noDataset -Encoding utf8NoBOM
                $map = Join-Path $TestDrive 'edition-map-broken.tsv'
                "$Broken`t$noDataset" | Set-Content -LiteralPath $map -Encoding utf8NoBOM
            }
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $out = Join-Path $TestDrive "out-ended-$([guid]::NewGuid().ToString('N'))"
            $result = & $InvokeBuilder $stubs $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', $out, '-JsonReport') $map
            $result.Exit | Should -Not -Be 0
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse
            $report = & $ReadBuildReport $out
            $report.status | Should -BeExactly 'failed'
            $datasets = & $DatasetsIn $out
            $datasets | Should -HaveCount $script:PublishedEditionSlugs.Count
            $datasets | Should -Match '\.NOT-FOR-PUBLICATION\.json$'
            $text = & $ChildText $result.Lines
            $text | Should -Match 'datasets that are none of its outputs'
            foreach ($dataset in $datasets) { $text | Should -Match ([regex]::Escape($dataset)) }
            @($report.leftBehind | Sort-Object) | Should -BeExactly @($datasets | Sort-Object)
        }

        It 'stops where a dataset cannot take the name of its report' {
            # A file of that name lies there already.
            $stubs = & $StubsEnding 'Rscript.ps1' @'
foreach ($spec in $args -match '^1000-1499-g=') {
    Set-Content -LiteralPath ($spec -replace '^[^=]+=' -replace '\.NOT-FOR-PUBLICATION') -Value 'an earlier file'
}
exit 0
'@
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $out = Join-Path $TestDrive 'out-no-rename'
            $result = & $InvokeBuilder $stubs $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', $out, '-JsonReport') $null
            $result.Exit | Should -Not -Be 0
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse
            $report = & $ReadBuildReport $out
            $report.status | Should -BeExactly 'failed'
            @($report.leftBehind) -match '\.1000-1499-g\.NOT-FOR-PUBLICATION\.json$' | Should -HaveCount 1
            @($report.outputFilePaths) -match '1000-1499-g' | Should -BeNullOrEmpty
        }

        It 'names what it leaves behind also in a session that stops at errors' {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $out = Join-Path $TestDrive 'out-session-stop'
            $twins = Join-Path $TestDrive 'twins-session-stop'
            $session = & $SessionWith 'Stop' "-Token $SyntheticToken -EditionSet -OutputDir $(& $Quote $out) -UnwithheldTwinDir $(& $Quote $twins)"
            $result = & $InvokeBuilder (& $StubsEnding 'Rscript.ps1' 'exit 1') $QuartoLog $RscriptLog $Dataset5 @() $null $session
            $result.Exit | Should -Not -Be 0
            $text = & $ChildText $result.Lines
            foreach ($file in @(& $DatasetsIn $out) + @((Get-ChildItem -LiteralPath $twins -File).FullName)) {
                $text | Should -Match ([regex]::Escape($file))
            }
            & $DatasetsIn $out | Should -HaveCount $script:PublishedEditionSlugs.Count
        }
    }

    Context 'A refusal, whatever the caller does with errors' {
        It 'stops <What> before any child runs, where errors are <By>' -ForEach @(
            foreach ($by in 'shown', 'silenced by the call', 'silenced by the session') {
                @{ By = $by; What = 'one DOI for the whole set'; Typed = '-CitationDoi 10.5281/zenodo.1' }
                @{ By = $by; What = 'a list of DOIs that leaves editions out'; Typed = "-EditionCitationDoi 'overall=10.5281/zenodo.1'" }
                @{ By = $by; What = 'an unknown preset'; Typed = '-Preset nonsense' }
                @{ By = $by; What = 'a value that the data step would read as an option'; Typed = '@{ CitationEdition = ''--includeNonCorePatients'' }' }
                @{ By = $by; What = 'a folder for the twins in the output directory'; Typed = '-UnwithheldTwinDir OUT/twins' }
                @{ By = $by; What = 'a folder on a drive that does not exist'; Typed = '-UnwithheldTwinDir NoSuchDrive:/twins' }
                @{ By = $by; What = 'a folder below a file'; Typed = '-UnwithheldTwinDir FILE/twins' }
                @{ By = $by; What = 'a host of white space'; Typed = "-Dhis2Hostname ' '" }
            }
        ) {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $out = Join-Path $TestDrive 'out-silenced'
            $typedArguments = "-Token $SyntheticToken -EditionSet -OutputDir $(& $Quote $out) $($Typed -creplace 'OUT', (& $Quote $out).Trim("'") -creplace 'FILE', (& $Quote $Dataset5).Trim("'"))"
            if ($By -like '*call') { $typedArguments += ' -ErrorAction SilentlyContinue' }
            $session = & $SessionWith ($By -like '*session' ? 'SilentlyContinue' : 'Continue') $typedArguments
            if ($Typed.StartsWith('@{')) {
                # A command line hands no parameter a value that starts with a dash, but a splat does.
                $text = (Get-Content -LiteralPath $session -Raw).Replace($Typed, '@more')
                Set-Content -LiteralPath $session -Value "`$more = $Typed`n$text" -Encoding utf8NoBOM
            }
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @() $null $session
            $result.Exit | Should -Not -Be 0
            # A session that silences errors goes on after any that a script of it throws.
            if ($By -notlike '*session') { & $ChildText $result.Lines | Should -Not -Match 'The caller goes on' }
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse
        }
    }

    Context 'A folder with the rights that a share gives' {
        It '<What>' -ForEach @(
            # On Unix, a folder whose parent may only be entered can be asked whether it is a link.
            @{ What = 'takes a folder for the twins below one that may be entered but not listed'; Limited = 'shut'; Rights = '(RD)'; Mode = '311'; Twins = 'shut/mine'; Refused = $null; Says = $null }
            if ($IsWindows) {
                @{ What = 'takes a folder for the twins that lets nothing be deleted, and says what stays there'; Limited = 'kept'; Rights = '(OI)(CI)(DE,DC)'; Mode = $null; Twins = 'kept'; Refused = $null; Says = 'stays, since its folder lets nothing be deleted' }
            }
            @{ What = 'takes an output directory with a folder in it that may not be listed'; Limited = 'out/closed'; Rights = '(RD)'; Mode = '000'; Twins = 'twins'; Refused = $null; Says = $null }
            @{ What = 'refuses an output directory that takes no file'; Limited = 'out'; Rights = '(WD)'; Mode = '555'; Twins = 'twins'; Refused = 'takes no file'; Says = $null }
            if ($IsWindows) {
                @{ What = 'refuses an output directory where a dataset could not take the name of its report'; Limited = 'out'; Rights = '(OI)(CI)(DE,DC)'; Mode = $null; Twins = 'twins'; Refused = 'lets it not be renamed'; Says = $null }
            }
        ) {
            $root = (New-Item -ItemType Directory -Path (Join-Path $TestDrive "rights-$([guid]::NewGuid().ToString('N'))")).FullName
            foreach ($folder in 'out', $Twins, $Limited) { New-Item -ItemType Directory -Force -Path (Join-Path $root $folder) | Out-Null }
            $target = Join-Path $root $Limited
            $user = if ($IsWindows) { "*$([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value)" }
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            try {
                if ($IsWindows) { icacls $target /deny "${user}:$Rights" | Out-Null } else { chmod $Mode $target }
                $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                    '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', (Join-Path $root 'out'),
                    '-UnwithheldTwinDir', (Join-Path $root $Twins)) $null
            } finally {
                if ($IsWindows) { icacls $target /remove:d $user /T | Out-Null } else { chmod 755 $target }
            }
            $text = & $ChildText $result.Lines
            if ($Refused) {
                # The administrator of a Unix system writes everywhere.
                if ($IsWindows -or (id -u) -ne '0') {
                    $result.Exit | Should -Not -Be 0
                    $text | Should -Match $Refused
                    Test-Path -LiteralPath $RscriptLog | Should -BeFalse
                }
            } else {
                $result.Exit | Should -Be 0 -Because $text
                @(Get-ChildItem -LiteralPath (Join-Path $root $Twins) -File -Filter '*.UNWITHHELD-TWIN.json') |
                    Should -HaveCount $script:PublishedEditionSlugs.Count
                if ($Says) { $text | Should -Match $Says }
            }
        }

        It 'renders a stored dataset into an output directory that lets nothing be renamed, where it renames nothing' -Skip:(-not $IsWindows) {
            $out = (New-Item -ItemType Directory -Path (Join-Path $TestDrive "stored-$([guid]::NewGuid().ToString('N'))")).FullName
            $user = "*$([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value)"
            try {
                icacls $out /deny "${user}:(OI)(CI)(DE,DC)" | Out-Null
                $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $null @('-DataFile', $Dataset5, '-OutputDir', $out) $null
            } finally {
                icacls $out /remove:d $user /T | Out-Null
            }
            $result.Exit | Should -Be 0 -Because (& $ChildText $result.Lines)
        }
    }

    Context 'A fresh checkout, which has no folder of the default output directory' {
        It 'builds <What>' -ForEach @(
            @{ What = 'a set with a folder for its twins'; Private = 'twins'; Typed = '-EditionSet -UnwithheldTwinDir' }
            @{ What = 'a single report with a folder for the archive'; Private = 'archive'; Typed = '-BackupDataset -BackupDir' }
            @{ What = 'a set with neither'; Private = ''; Typed = '-EditionSet' }
        ) {
            $checkout = Join-Path $TestDrive "checkout-$([guid]::NewGuid().ToString('N'))"
            $report = New-Item -ItemType Directory -Path (Join-Path $checkout 'reports/Reference-Report')
            $scripts = New-Item -ItemType Directory -Path (Join-Path $checkout 'scripts/modules')
            Copy-Item -Recurse -LiteralPath (Join-Path $ScriptsDir 'modules/NeoIPC-Tools') -Destination $scripts
            Copy-Item -LiteralPath $BuilderPath -Destination $scripts.Parent
            Copy-Item -Recurse -LiteralPath (Join-Path $ScriptsDir '../reports/common') -Destination $report.Parent
            Get-ChildItem -LiteralPath (Join-Path $ScriptsDir '../reports/Reference-Report') -File | Copy-Item -Destination $report
            $folder = $Private ? (Join-Path $checkout $Private) : $null
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $result = & $InvokeBuilderAnsweredHost $StubsDir $QuartoLog $RscriptLog $Dataset5 (
                "& $(& $Quote (Join-Path $scripts.Parent 'Build-ReferenceReport.ps1')) -Token $SyntheticToken -JsonReport $Typed $($folder ? (& $Quote $folder) : '')"
            ) @()
            $result.Thrown | Should -BeNullOrEmpty
            $result.Errors | Should -BeNullOrEmpty
            (& $ReadBuildReport (Join-Path $report '_output')).status | Should -BeExactly 'success'
            if ($folder) { @(Get-ChildItem -LiteralPath $folder -File) | Should -Not -BeNullOrEmpty }
        }
    }

    Context 'An output directory below a file, which cannot be made' {
        It 'ends <What> before any child runs' -ForEach @(
            @{ What = 'the build of a set'; Stored = $false }
            @{ What = 'the render of a stored dataset'; Stored = $true }
        ) {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $out = Join-Path $Dataset5 'out'
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-OutputDir', $out
                if ($Stored) { '-DataFile', $Dataset5 } else { '-Token', $SyntheticToken, '-EditionSet' }
            ) $null
            $result.Exit | Should -Not -Be 0
            & $ChildText $result.Lines | Should -Match ([regex]::Escape($out))
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse
        }
    }

    Context 'A dataset that cannot be removed after the render' {
        It 'is named as left behind, where the call <What>' -Skip:(-not $IsWindows) -ForEach @(
            @{ What = 'shows errors'; Preference = 'Continue' }
            @{ What = 'stops at errors'; Preference = 'Stop' }
        ) {
            Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
            $out = Join-Path $TestDrive "out-held-$Preference"
            # A reader that lets the file be read and not deleted, as a viewer may; it lives as long as the build.
            $stubs = & $StubsEnding 'quarto.ps1' @"
`$dataset = Get-ChildItem -LiteralPath $(& $Quote $out) -File -Filter '*.json'
`$global:heldByTest = [System.IO.File]::Open(`$dataset.FullName, 'Open', 'Read', 'Read')
exit 0
"@
            $result = & $InvokeBuilder $stubs $QuartoLog $RscriptLog $Dataset5 @() $null (
                & $SessionWith 'Continue' "-Token $SyntheticToken -OutputDir $(& $Quote $out) -JsonReport -ErrorAction $Preference")
            $text = & $ChildText $result.Lines
            $dataset = & $DatasetsIn $out
            $dataset | Should -HaveCount 1
            $result.Exit | Should -Be 0 -Because $text
            $text | Should -Match 'cannot be removed'
            $text | Should -Match 'datasets that are none of its outputs'
            $report = & $ReadBuildReport $out
            $report.status | Should -BeExactly 'success'
            @($report.leftBehind) | Should -BeExactly $dataset
        }
    }

    Context 'An edition set build refuses inputs that fight the whole-range import' {
        It 'refuses an import bound by -<_>' -ForEach 'BirthWeightFrom', 'BirthWeightTo', 'GestationWeeksFrom', 'GestationWeeksTo' {
            Remove-Item -LiteralPath $RscriptLog, $QuartoLog -ErrorAction SilentlyContinue
            $Out = Join-Path $TestDrive 'out-set-bound'
            $result = & $InvokeBuilder $StubsDir $QuartoLog $RscriptLog $Dataset5 @(
                '-Token', $SyntheticToken, '-EditionSet', '-OutputDir', $Out, "-$_", '25'
            ) $null
            $result.Exit | Should -Not -Be 0
            @((& $ChildText $result.Lines) | Where-Object { $_ -match 'whole-range import' }) |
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
            @((& $ChildText $result.Lines) | Where-Object { $_ -match 'renders one existing dataset' }) |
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

Describe 'The harness child-text normalizer' {
    # Every message assertion reads the child through this normalizer, so it takes one direct
    # test: the phrase below is whole only while both the escape stripping and the joining work.
    It 'keeps a phrase whole across an escape sequence and a line break' {
        $esc = [char]0x1B
        & $ChildText @('first the' + $esc + '[38;5;9m phrase', 'continues here') |
            Should -Match 'the phrase continues'
    }
}
