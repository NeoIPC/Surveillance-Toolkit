#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Tests scripts/Install-PowerShellModule.ps1 against stand-in gallery commands, and holds the workflows to
    calling that script instead of a bare Install-Module or Install-PSResource.
.DESCRIPTION
    The installer takes a table of module names to version ranges, tries the gallery up to four times
    with growing pauses, asks again only for what is still missing, and ends the step when a module stays
    missing. Its reading is Get-Module -ListAvailable and its import check runs in a process of its own, so
    the tests stand in only the gallery's own command: each stand-in call is logged and handed to the
    Describe's behaviour, which throws for a failed attempt or publishes a minimal module into a probe
    repository the test puts on the module path — the script's reading and its child-process import then run
    for real against what arrived. The probe modules stand in under names no job installs, so a module the
    environment already carries can satisfy nothing here by accident.

    The guard parses every YAML file under .github with powershell-yaml, parses each block that runs in
    PowerShell with the PowerShell parser, and follows the text a bash block hands to pwsh -Command into the
    same walk: a command node named Install-Module or Install-PSResource is a finding, and comments stay
    invisible to both parsers. That the walk finds what it must is asserted on planted text of its own,
    since a guard that finds nothing may be broken rather than clean. What its walk cannot see: a pwsh
    invocation whose -Command text is built at run time (no literal to follow) is reported rather than
    passed over, and a pwsh call spread over several bash lines hides behind a parser that reads one.

    Run: Invoke-Pester ./scripts/modules/NeoIPC-Tools/Tests/ModuleInstall.Tests.ps1
#>

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:Target = Join-Path $script:RepoRoot 'scripts/Install-PowerShellModule.ps1'

    function script:Write-TestText([string]$Path, [string]$Text) {
        $parent = Split-Path -Parent $Path
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        # The global holder again: this runs inside the installer's script scope, where script: is bound.
        [System.IO.File]::WriteAllText($Path, ($Text -replace "`r`n", "`n"), $global:NeoIPCModuleInstallState.utf8)
    }

    # The one stand-in for the gallery: every call is logged with what was bound, counted per name, and
    # handed to the Describe's behaviour scriptblock, which fails the attempt or publishes the module. The
    # stand-in runs inside the called script's own script scope, where script: binds to that script, so the
    # shared state stands in one global holder the tests fill in Start-ProbeRepo.
    function script:Install-PSResource {
        [CmdletBinding()]
        param(
            [string]$Name,
            [string]$Version,
            [string]$Scope,
            [switch]$TrustRepository,
            [switch]$AcceptLicense,
            [switch]$Quiet
        )
        $state = $global:NeoIPCModuleInstallState
        # PSBoundParametersDictionary has no Clone; the keys are the parameters the call bound.
        $bound = @{}
        foreach ($key in $PSBoundParameters.Keys) { $bound[$key] = $PSBoundParameters[$key] }
        $state.calls.Add(@{ Name = $Name; Version = $Version; Bound = $bound })
        if (-not $state.byName.ContainsKey($Name)) { $state.byName[$Name] = 0 }
        $state.byName[$Name]++
        & $state.behaviour -Name $Name -Version $Version -Attempt $state.byName[$Name]
    }

    function script:Publish-ProbeModule([string]$Name, [string]$Version, [switch]$Unimportable) {
        $dir = Join-Path $global:NeoIPCModuleInstallState.repo (Join-Path $Name $Version)
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $psd1 = @(
            '@{'
            "    RootModule = '$Name.psm1'"
            "    ModuleVersion = '$Version'"
            "    GUID = '$([guid]::NewGuid())'"
            "    Author = 'NeoIPC-Tools tests'"
            "    Description = 'stand-in module for the installer tests'"
            '}'
        ) -join "`n"
        Write-TestText (Join-Path $dir "$Name.psd1") $psd1
        $psm1 = if ($Unimportable) { "throw 'this stand-in module refuses to load'" } else { '$script:NeoIPCProbeLoaded = $true' }
        Write-TestText (Join-Path $dir "$Name.psm1") $psm1
    }

    function script:Start-ProbeRepo {
        $script:ProbeRepo = Join-Path $TestDrive ('probe-repo-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:ProbeRepo -Force | Out-Null
        $script:SavedModulePath = $env:PSModulePath
        $env:PSModulePath = $script:ProbeRepo + [System.IO.Path]::PathSeparator + $env:PSModulePath
        $global:NeoIPCModuleInstallState = @{
            calls     = [System.Collections.Generic.List[hashtable]]::new()
            byName    = @{}
            repo      = $script:ProbeRepo
            utf8      = [System.Text.UTF8Encoding]::new($false)
            behaviour = { param($Name, $Version, $Attempt) Publish-ProbeModule -Name $Name -Version '1.0.0' }
        }
    }

    # The test owns its save and restore of PSModulePath (the environment-scope gate exempts test scripts).
    function script:Stop-ProbeRepo {
        if ($null -ne $script:SavedModulePath) { $env:PSModulePath = $script:SavedModulePath }
        Remove-Variable -Name NeoIPCModuleInstallState -Scope Global -ErrorAction SilentlyContinue
    }

    function script:Invoke-Installer([hashtable]$Spec) {
        # Runs the installer as the workflow step calls it, with no pauses, and returns what came back:
        # Error holds the terminating error, if the run ended with one; Lines holds the plain lines;
        # Records holds every item that was neither a string nor a Write-Host record — an ErrorRecord or
        # a WarningRecord reaching the step's merged streams would litter the GitHub log with what nobody acts on.
        $failure = $null
        $raw = [System.Collections.Generic.List[object]]::new()
        # Collected as they arrive: a run that ends with a throw binds nothing to an assignment, and the
        # plain lines printed before it would leave the test blind to them.
        try {
            & $script:Target -Module $Spec -PauseSeconds 0, 0, 0 2>&1 3>&1 6>&1 | ForEach-Object { $raw.Add($_) }
        } catch {
            $failure = $_
        }
        $lines = [System.Collections.Generic.List[string]]::new()
        $records = [System.Collections.Generic.List[object]]::new()
        foreach ($item in $raw) {
            if ($item -is [System.Management.Automation.InformationRecord]) { $lines.Add([string]$item.MessageData) }
            elseif ($item -is [string]) { $lines.Add($item) }
            else { $records.Add($item) }
        }
        @{ Error = $failure; Lines = $lines; Records = $records }
    }

    # ── the guard: YAML to PowerShell text ───────────────────────────────────────────────────────────────
    $script:ForbiddenInstalls = @('Install-Module', 'Install-PSResource')

    function script:Get-RunBlocks {
        # Every step-like mapping with a string run:, wherever the document nests it, with the shell it
        # names. Workflows and composite actions differ only above the steps, so the walk is by shape.
        param($Node, [string]$Where, [System.Collections.Generic.List[hashtable]]$Into)
        if ($Node -is [System.Collections.IDictionary]) {
            if ($Node.Contains('run') -and $Node['run'] -is [string]) {
                $Into.Add(@{ Where = $Where; Shell = [string]$Node['shell']; Run = [string]$Node['run'] })
            }
            foreach ($key in $Node.Keys) { Get-RunBlocks -Node $Node[$key] -Where $Where -Into $Into }
        } elseif ($Node -isnot [string] -and $Node -is [System.Collections.IEnumerable]) {
            foreach ($child in $Node) { Get-RunBlocks -Node $child -Where $Where -Into $Into }
        }
    }

    function script:Find-BareModuleInstall {
        # One walk of PowerShell text: every command node named Install-Module or Install-PSResource is a
        # finding; every pwsh command's -Command literal is parsed and walked in turn. A comment stays a
        # comment to the parser, and so is invisible here.
        param([string]$Text, [string]$Where)
        $found = [System.Collections.Generic.List[string]]::new()
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$null, [ref]$parseErrors)
        if ($parseErrors) {
            $found.Add("$Where`: unparseable PowerShell text ($($parseErrors.Count) parse error(s))")
            return $found
        }
        foreach ($command in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
            $name = $command.GetCommandName()
            if ($null -ne $name -and $script:ForbiddenInstalls -contains $name) {
                $found.Add("$Where`:$($command.Extent.StartLineNumber): $name")
            } elseif ($null -ne $name -and $name -imatch '(^|[\\/])pwsh(\.exe)?$') {
                # The guard follows -Command and -c only as written; a call whose parameter name the parser
                # abbreviates further than this walk reads names the pwsh command and nothing more.
                $elements = @($command.CommandElements)
                for ($i = 0; $i -lt $elements.Count - 1; $i++) {
                    if ($elements[$i] -is [System.Management.Automation.Language.CommandParameterAst] -and
                        $elements[$i].ParameterName -imatch '^(Command|c)$') {
                        $argument = $elements[$i + 1]
                        if ($argument -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                            foreach ($nested in Find-BareModuleInstall -Text $argument.Value -Where "$Where via pwsh -Command") { $found.Add($nested) }
                        } elseif ($argument -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) {
                            foreach ($hit in [regex]::Matches($argument.Extent.Text, '(?i)\bInstall-(Module|PSResource)\b')) {
                                $found.Add("$Where`: interpolated pwsh -Command text names $($hit.Value)")
                            }
                        } else {
                            $found.Add("$Where`: pwsh -Command text is not a literal the guard can follow")
                        }
                    }
                }
            }
        }
        return $found
    }

    function script:Find-BashPwshFindings {
        # A bash block hides PowerShell in what it hands to pwsh. One line per pwsh call: parse what the
        # PowerShell parser accepts, and follow the quoted -Command text of what it does not, because a
        # bash substitution on the line stops the parse before the danger. A -Command that reaches no
        # literal is reported, never passed over.
        param([string]$RunText, [string]$Where)
        $found = [System.Collections.Generic.List[string]]::new()
        $lineNumbers = @($RunText -split "`n")
        for ($n = 0; $n -lt $lineNumbers.Count; $n++) {
            $line = $lineNumbers[$n].Trim()
            if ($line -match '^#' -or $line -notmatch '(?<!\w)pwsh(\.exe)?(\s|$)') { continue }
            $parseErrors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseInput($line, [ref]$null, [ref]$parseErrors)
            $where = "$Where`:$($n + 1)"
            if (-not $parseErrors) {
                foreach ($hit in Find-BareModuleInstall -Text $line -Where $where) { $found.Add($hit) }
                continue
            }
            $literals = @([regex]::Matches($line, "(?is)-Command\s+'([^']*)'")) +
                         @([regex]::Matches($line, '(?s)-Command\s+"((?:[^"\\]|\\.)*)"'))
            if ($literals.Count -eq 0) {
                if ($line -imatch '(?<!\w)pwsh(\.exe)?\b.*\s-(Command|c)(\s|$)') {
                    $found.Add("$where`: pwsh -Command text is not a literal the guard can follow")
                }
                continue
            }
            foreach ($literal in $literals) {
                foreach ($hit in Find-BareModuleInstall -Text $literal.Groups[1].Value -Where "$where via pwsh -Command") { $found.Add($hit) }
            }
        }
        return $found
    }

    function script:Find-BareInstallsInFile([string]$Path) {
        Import-Module powershell-yaml -ErrorAction Stop
        $document = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Yaml
        $blocks = [System.Collections.Generic.List[hashtable]]::new()
        if ($document['jobs'] -is [System.Collections.IDictionary]) {
            foreach ($jobName in $document['jobs'].Keys) {
                Get-RunBlocks -Node $document['jobs'][$jobName] -Where "$([System.IO.Path]::GetFileName($Path))#$jobName" -Into $blocks
            }
        } else {
            Get-RunBlocks -Node $document -Where ([System.IO.Path]::GetFileName($Path)) -Into $blocks
        }
        $found = [System.Collections.Generic.List[string]]::new()
        foreach ($block in $blocks) {
            if ($block.Shell -imatch '^(pwsh|powershell)') {
                foreach ($hit in Find-BareModuleInstall -Text $block.Run -Where $block.Where) { $found.Add($hit) }
            } else {
                foreach ($hit in Find-BashPwshFindings -RunText $block.Run -Where $block.Where) { $found.Add($hit) }
            }
        }
        return $found
    }

    function script:Get-PwshTexts {
        # The PowerShell texts a step carries: a pwsh step's whole run, a bash step's pwsh lines and their
        # quoted -Command literals — the same reach the guard walks, for reading commands out, not in.
        param([hashtable]$Block)
        if ($Block.Shell -imatch '^pwsh') { return @($Block.Run) }
        $texts = [System.Collections.Generic.List[string]]::new()
        foreach ($line in ($Block.Run -split "`n")) {
            $t = $line.Trim()
            if ($t -match '^#' -or $t -notmatch '(?<!\w)pwsh(\.exe)?(\s|$)') { continue }
            $parseErrors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseInput($t, [ref]$null, [ref]$parseErrors)
            if (-not $parseErrors) { $texts.Add($t); continue }
            foreach ($m in @([regex]::Matches($t, "(?is)-Command\s+'([^']*)'")) + @([regex]::Matches($t, '(?s)-Command\s+"((?:[^"\\]|\\.)*)"'))) {
                $texts.Add($m.Groups[1].Value)
            }
        }
        return $texts
    }

    function script:Get-ModuleTables([string]$PwshText) {
        # Every call of Install-PowerShellModule.ps1 with its -Module table, as name=range texts.
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($PwshText, [ref]$null, [ref]$parseErrors)
        if ($parseErrors) { return @() }
        $tables = [System.Collections.Generic.List[string]]::new()
        foreach ($command in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
            $name = $command.GetCommandName()
            if ($null -eq $name) { continue }
            $elements = @($command.CommandElements)
            if ($name -imatch '(^|[\\/])pwsh(\.exe)?$') {
                # The same reach Find-BareModuleInstall has: the tables a bash step hands through
                # pwsh -Command are tables of that job too.
                for ($i = 0; $i -lt $elements.Count - 1; $i++) {
                    if ($elements[$i] -is [System.Management.Automation.Language.CommandParameterAst] -and
                        $elements[$i].ParameterName -imatch '^(Command|c)$' -and
                        $elements[$i + 1] -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                        foreach ($nested in Get-ModuleTables -PwshText $elements[$i + 1].Value) { $tables.Add($nested) }
                    }
                }
                continue
            }
            if ($name -notlike '*Install-PowerShellModule.ps1') { continue }
            for ($i = 0; $i -lt $elements.Count - 1; $i++) {
                if ($elements[$i] -is [System.Management.Automation.Language.CommandParameterAst] -and
                    $elements[$i].ParameterName -imatch '^Module$' -and
                    $elements[$i + 1] -is [System.Management.Automation.Language.HashtableAst]) {
                    $pairs = [System.Collections.Generic.List[string]]::new()
                    foreach ($pair in $elements[$i + 1].KeyValuePairs) {
                        $pairs.Add("$($pair.Item1.Extent.Text.Trim([char]34, [char]39))=$($pair.Item2.Extent.Text.Trim([char]34, [char]39))")
                    }
                    # Ordinal order decides the joined text, so it does not drift with the machine's culture.
                    # List.Sort in place: [array]::Sort takes a List as a converted copy and sorts that away.
                    $pairs.Sort([StringComparer]::Ordinal)
                    $tables.Add($pairs -join '; ')
                }
            }
        }
        return $tables
    }
}

Describe 'Install-PowerShellModule.ps1 against a flaky gallery' {
    BeforeAll { script:Start-ProbeRepo }
    AfterAll { script:Stop-ProbeRepo }

    It 'installs when the gallery answers on the third attempt, leaving plain lines for the two that failed' {
        $global:NeoIPCModuleInstallState.behaviour = {
            param($Name, $Version, $Attempt)
            if ($Attempt -le 2) { throw "the gallery did not answer (attempt $Attempt)" }
            Publish-ProbeModule -Name $Name -Version '1.2.3'
        }
        $run = script:Invoke-Installer @{ 'NeoIPCModInstallProbe1' = '' }
        $run.Error | Should -BeNullOrEmpty -Because 'the third attempt delivered the module'
        $asked = @($global:NeoIPCModuleInstallState.calls | Where-Object { $_.Name -eq 'NeoIPCModInstallProbe1' })
        $asked.Count | Should -Be 3 -Because 'two failed attempts and the one that delivered'
        $joined = $run.Lines -join "`n"
        $joined | Should -Match 'attempt 1' -Because 'the failed attempts leave a plain line each'
        $joined | Should -Match 'attempt 2'
        $joined | Should -Match 'NeoIPCModInstallProbe1'
        $joined | Should -Match 'the gallery did not answer' -Because 'the plain line carries the gallery error, not only the attempt number'
        $ready = Get-Module -ListAvailable -Name 'NeoIPCModInstallProbe1'
        @($ready).Count | Should -Be 1 -Because 'the module the third attempt delivered is on the path'
    }

    It 'ends with an error naming module, range, and the last gallery error after four attempts' {
        $global:NeoIPCModuleInstallState.behaviour = {
            param($Name, $Version, $Attempt)
            throw "the gallery knew no package $Name (attempt $Attempt)"
        }
        $run = script:Invoke-Installer @{ 'NeoIPCModInstallProbe2' = '0.4.12' }
        $asked = @($global:NeoIPCModuleInstallState.calls | Where-Object { $_.Name -eq 'NeoIPCModInstallProbe2' })
        $asked.Count | Should -Be 4 -Because 'the fourth attempt is the last try'
        $run.Error | Should -Not -BeNullOrEmpty
        $message = $run.Error.Exception.Message
        $message | Should -BeLike '*NeoIPCModInstallProbe2*' -Because 'the error names the module'
        $message | Should -BeLike '*0.4.12*' -Because 'the error names the version it was asked for'
        $message | Should -BeLike '*attempt 4*' -Because 'the error carries the last gallery error in its own words'
        $message | Should -Not -BeLike '*.ps1*' -Because 'the error keeps the gallery''s words without any stack'
    }

    It 'asks the gallery again only for what is still missing' {
        $global:NeoIPCModuleInstallState.behaviour = {
            param($Name, $Version, $Attempt)
            if ($Name -eq 'NeoIPCModInstallProbeB' -and $Attempt -eq 1) { throw 'the gallery did not answer' }
            Publish-ProbeModule -Name $Name -Version '1.0.0'
        }
        $run = script:Invoke-Installer @{ 'NeoIPCModInstallProbeA' = ''; 'NeoIPCModInstallProbeB' = '' }
        $run.Error | Should -BeNullOrEmpty
        $a = @($global:NeoIPCModuleInstallState.calls | Where-Object { $_.Name -eq 'NeoIPCModInstallProbeA' })
        $b = @($global:NeoIPCModuleInstallState.calls | Where-Object { $_.Name -eq 'NeoIPCModInstallProbeB' })
        $a.Count | Should -Be 1 -Because 'the module the first attempt delivered is never asked for again'
        $b.Count | Should -Be 2 -Because 'the flaky one is asked until it delivers'
    }

    It 'refuses a module arriving in a version outside the range, naming both versions' {
        $global:NeoIPCModuleInstallState.behaviour = {
            param($Name, $Version, $Attempt)
            Publish-ProbeModule -Name $Name -Version '0.4.11'
        }
        $run = script:Invoke-Installer @{ 'NeoIPCModInstallProbe4' = '0.4.12' }
        $asked = @($global:NeoIPCModuleInstallState.calls | Where-Object { $_.Name -eq 'NeoIPCModInstallProbe4' })
        $asked.Count | Should -Be 4 -Because 'a wrong version counts as missing, so all attempts are spent'
        $run.Error | Should -Not -BeNullOrEmpty
        $message = $run.Error.Exception.Message
        $message | Should -BeLike '*0.4.11*' -Because 'the error names the version that arrived'
        $message | Should -BeLike '*0.4.12*' -Because 'the error names the version that was asked for'
        $printed = ($run.Lines -join "`n")
        $printed | Should -Match 'does not satisfy' -Because 'the plain line of each refused attempt carries why the version was refused'
        $printed | Should -Not -Match 'Hashtable\[' -Because 'a line prints the reason, not a type name'
    }

    It 'refuses a module that is present but does not import' {
        $global:NeoIPCModuleInstallState.behaviour = {
            param($Name, $Version, $Attempt)
            Publish-ProbeModule -Name $Name -Version '2.0.0' -Unimportable
        }
        $run = script:Invoke-Installer @{ 'NeoIPCModInstallProbe5' = '2.0.0' }
        $asked = @($global:NeoIPCModuleInstallState.calls | Where-Object { $_.Name -eq 'NeoIPCModInstallProbe5' })
        $asked.Count | Should -Be 4 -Because 'an unimportable module counts as missing'
        $run.Error | Should -Not -BeNullOrEmpty
        $run.Error.Exception.Message | Should -BeLike '*NeoIPCModInstallProbe5*'
    }

    It 'leaves no error and no warning record on the merged streams when a later attempt repairs an earlier one' {
        $global:NeoIPCModuleInstallState.behaviour = {
            param($Name, $Version, $Attempt)
            if ($Attempt -eq 1) { throw 'the gallery did not answer' }
            Publish-ProbeModule -Name $Name -Version '1.0.0'
        }
        $run = script:Invoke-Installer @{ 'NeoIPCModInstallProbe6' = '' }
        $run.Error | Should -BeNullOrEmpty
        @($run.Records).Count | Should -Be 0 -Because 'a repaired failure leaves no error or warning for GitHub to annotate'
    }

    It 'passes the version ranges through as given and installs an empty one with no version' {
        $global:NeoIPCModuleInstallState.behaviour = {
            param($Name, $Version, $Attempt)
            $arrived = switch ($Name) {
                'NeoIPCModInstallProbeR1' { '6.5.0' }
                'NeoIPCModInstallProbeR2' { '0.4.12' }
                default { '9.9.9' }
            }
            Publish-ProbeModule -Name $Name -Version $arrived
        }
        $run = script:Invoke-Installer @{
            'NeoIPCModInstallProbeR1' = '[6.0,7.0)'
            'NeoIPCModInstallProbeR2' = '0.4.12'
            'NeoIPCModInstallProbeR3' = ''
        }
        $run.Error | Should -BeNullOrEmpty
        $r1 = $global:NeoIPCModuleInstallState.calls | Where-Object { $_.Name -eq 'NeoIPCModInstallProbeR1' }
        $r2 = $global:NeoIPCModuleInstallState.calls | Where-Object { $_.Name -eq 'NeoIPCModInstallProbeR2' }
        $r3 = $global:NeoIPCModuleInstallState.calls | Where-Object { $_.Name -eq 'NeoIPCModInstallProbeR3' }
        $r1.Bound['Version'] | Should -BeExactly '[6.0,7.0)' -Because 'the range reaches the gallery command as written'
        $r2.Bound['Version'] | Should -BeExactly '0.4.12'
        $r3.Bound.ContainsKey('Version') | Should -BeFalse -Because 'an empty text installs with no -Version'
    }

    It 'takes a module an errored gallery call had already delivered' {
        $global:NeoIPCModuleInstallState.behaviour = {
            param($Name, $Version, $Attempt)
            Publish-ProbeModule -Name $Name -Version '1.0.0'
            throw 'the gallery call errored after it had installed the module'
        }
        $run = script:Invoke-Installer @{ 'NeoIPCModInstallProbeLate' = '' }
        $run.Error | Should -BeNullOrEmpty -Because 'the module is there and imports, whatever the failing call reported'
        $asked = @($global:NeoIPCModuleInstallState.calls | Where-Object { $_.Name -eq 'NeoIPCModInstallProbeLate' })
        $asked.Count | Should -Be 1 -Because 'the attempt that delivered ends the work, with no second call to spoil it'
        ($run.Lines -join "`n") | Should -Match 'imports' -Because 'the plain line says what the check found'
    }

    It 'imports and reports the version the range asked for, not the highest on the path' {
        Publish-ProbeModule -Name 'NeoIPCModInstallProbeHi' -Version '9.9.9' -Unimportable
        $global:NeoIPCModuleInstallState.behaviour = {
            param($Name, $Version, $Attempt)
            Publish-ProbeModule -Name $Name -Version '0.4.12'
        }
        $run = script:Invoke-Installer @{ 'NeoIPCModInstallProbeHi' = '0.4.12' }
        $run.Error | Should -BeNullOrEmpty -Because 'the asked-for version stands on the path and imports, whatever a higher one beside it does'
        ($run.Lines -join "`n") | Should -Match 'installed as 0\.4\.12' -Because 'the line names the version the range asked for and the check imported by its own path'
    }

    It 'leaves the caller''s session with none of the modules loaded' {
        $global:NeoIPCModuleInstallState.behaviour = {
            param($Name, $Version, $Attempt)
            Publish-ProbeModule -Name $Name -Version '1.0.0'
        }
        $run = script:Invoke-Installer @{ 'NeoIPCModInstallProbeChild' = '' }
        $run.Error | Should -BeNullOrEmpty -Because 'the module arrived and its import was checked'
        @(Get-Module -Name 'NeoIPCModInstallProbeChild').Count | Should -Be 0 -Because 'the import check ran in a process of its own, so a later Pester picks its own module'
    }
}

Describe 'Install-PowerShellModule.ps1 as a file' {
    It 'keeps its comment-based help readable' {
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:Target, [ref]$null, [ref]$parseErrors)
        $parseErrors.Count | Should -Be 0 -Because 'the file must parse'
        $ast.GetHelpContent() | Should -Not -BeNullOrEmpty -Because 'a lost help block fails silently, leaving Get-Help a synthesized syntax line'
    }
}

Describe 'The workflow guard''s own walk' {
    It 'finds a bare Install-Module in PowerShell text' {
        @(script:Find-BareModuleInstall -Text 'Install-Module -Name powershell-yaml -Force' -Where 'probe').Count |
            Should -Be 1
    }

    It 'finds an install hidden in a bash line''s pwsh -Command text' {
        $hits = @(script:Find-BashPwshFindings -RunText "  pwsh -NoProfile -Command 'Install-Module -Name X; Install-PSResource -Name Y'" -Where 'probe')
        $hits.Count | Should -Be 2
        ($hits -join "`n") | Should -Match 'Install-Module' -Because 'the bash line names both forbidden commands, and the guard names them back'
        ($hits -join "`n") | Should -Match 'Install-PSResource'
    }

    It 'finds an install named in an interpolated pwsh -Command' {
        @(script:Find-BareModuleInstall -Text 'pwsh -NoProfile -Command "Install-Module $mod"' -Where 'probe').Count |
            Should -Be 1 -Because 'an expandable -Command string is scanned for the two names, not skipped'
    }

    It 'follows pwsh -c as well as pwsh -Command' {
        @(script:Find-BashPwshFindings -RunText "pwsh -NoProfile -c 'Install-Module -Name X'" -Where 'probe').Count |
            Should -Be 1 -Because 'both spellings hand PowerShell to the same parser'
    }

    It 'follows a pwsh named by its path' {
        @(script:Find-BareModuleInstall -Text "/usr/bin/pwsh -NoProfile -Command 'Install-Module -Name X'" -Where 'probe').Count |
            Should -Be 1 -Because 'a bash step may name pwsh by path, and the command it hands is the same'
    }

    It 'reads a bash line the PowerShell parser cannot finish' {
        $hits = @(script:Find-BashPwshFindings -RunText 'if grep -q x file; then pwsh -NoProfile -Command "Install-Module -Name X"; fi' -Where 'probe')
        $hits.Count | Should -Be 1 -Because 'a bash conditional stops the parse before the pwsh call, and the quoted -Command text is read anyway'
        ($hits -join "`n") | Should -Match 'Install-Module'
    }

    It 'reports a bash line whose pwsh -Command text is no literal' {
        @(script:Find-BashPwshFindings -RunText 'for f in *; do pwsh -Command $(Get-Cmd); done' -Where 'probe').Count |
            Should -Be 1 -Because 'what the guard cannot read is said, never passed over'
    }

    It 'reports PowerShell text that does not parse' {
        @(script:Find-BareModuleInstall -Text 'if grep -q x; then Install-Module X; fi' -Where 'probe').Count |
            Should -Be 1 -Because 'unparseable text in a pwsh step is a finding, not silence'
    }

    It 'reads a powershell-shell step as PowerShell' {
        $yml = @(
            'jobs:'
            '  j:'
            '    steps:'
            '      - name: s'
            '        shell: powershell'
            '        run: Install-Module -Name X'
        ) -join "`n"
        $path = Join-Path $TestDrive 'ps-shell.yml'
        [System.IO.File]::WriteAllText($path, $yml, [System.Text.UTF8Encoding]::new($false))
        @(script:Find-BareInstallsInFile $path).Count |
            Should -Be 1 -Because 'a Windows PowerShell step runs the very commands the guard forbids'
    }

    It 'finds a bare install in a composite action' {
        $yml = @(
            'runs:'
            '  using: composite'
            '  steps:'
            '    - run: Install-Module -Name X'
            '      shell: pwsh'
        ) -join "`n"
        $path = Join-Path $TestDrive 'action.yml'
        [System.IO.File]::WriteAllText($path, $yml, [System.Text.UTF8Encoding]::new($false))
        @(script:Find-BareInstallsInFile $path).Count |
            Should -Be 1 -Because 'the composite actions beside build.yml are walked with the same care'
    }

    It 'leaves comments alone' {
        @(script:Find-BareModuleInstall -Text "# Install-Module is gone here`nWrite-Host 'ok'" -Where 'probe').Count |
            Should -Be 0 -Because 'what the parser sees as a comment is not a command'
    }

    It 'leaves a pwsh -File call alone' {
        @(script:Find-BashPwshFindings -RunText "pwsh -NoProfile -File scripts/Test-Something.ps1" -Where 'probe').Count |
            Should -Be 0 -Because 'the script a -File call runs is under scripts/ and its own gates'
    }

    It 'reports a pwsh -Command the guard cannot follow' {
        @(script:Find-BashPwshFindings -RunText 'pwsh -NoProfile -Command $builtCommand -Other x' -Where 'probe').Count |
            Should -Be 1 -Because 'a -Command with no literal to follow is said, never passed over'
    }
}

Describe 'No workflow installs a PowerShell module by itself' {
    It 'every .github YAML file calls the one installer instead of a bare install' {
        $found = [System.Collections.Generic.List[string]]::new()
        foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot '.github') -Recurse -File -Include '*.yml', '*.yaml') {
            foreach ($hit in script:Find-BareInstallsInFile $file.FullName) { $found.Add($hit) }
        }
        ($found -join "`n") | Should -BeExactly '' -Because 'a bare Install-Module or Install-PSResource retries nothing and fails loudly too late'
    }
}

Describe 'Every install of a module names the same module and constraints' {
    # The set the jobs pin today stands once in $script:expected below. A workflow edit that drops a module,
    # adds one, or changes a constraint on the way is a decision about what CI verifies, and this guard
    # refuses to let it pass as a slip.
    BeforeAll {
        Import-Module powershell-yaml -ErrorAction Stop
        $workflowPath = Join-Path $script:RepoRoot '.github/workflows/build.yml'
        $workflow = Get-Content -LiteralPath $workflowPath -Raw | ConvertFrom-Yaml
        $script:tablesByJob = @{}
        foreach ($jobName in $workflow['jobs'].Keys) {
            $blocks = [System.Collections.Generic.List[hashtable]]::new()
            script:Get-RunBlocks -Node $workflow['jobs'][$jobName] -Where "build.yml#$jobName" -Into $blocks
            $found = [System.Collections.Generic.List[string]]::new()
            foreach ($block in $blocks) {
                foreach ($text in script:Get-PwshTexts $block) {
                    foreach ($table in script:Get-ModuleTables $text) { $found.Add($table) }
                }
            }
            # Same as in Get-ModuleTables: unique first, then ordinal, culture on no path of this join.
            $unique = [System.Collections.Generic.List[string]]::new()
            foreach ($table in $found) { if (-not $unique.Contains($table)) { $unique.Add($table) } }
            $unique.Sort([StringComparer]::Ordinal)
            $script:tablesByJob[$jobName] = $unique -join ' + '
        }
        $script:expected = @{
            'string-layers'         = 'powershell-yaml=0.4.12'
            'yaml-reader-agreement' = 'Pester=[6.0,7.0); powershell-yaml=0.4.12'
            'build-docs'            = 'Pester=[6.0,7.0) + powershell-yaml=0.4.12'
            'build-metadata'        = 'PSScriptAnalyzer=; Pester=[6.0,7.0); powershell-yaml=0.4.12'
        }
    }

    It 'each job that installed modules names them through the installer, unchanged' {
        foreach ($jobName in $script:expected.Keys) {
            $script:tablesByJob[$jobName] | Should -Be $script:expected[$jobName] -Because "job $jobName keeps exactly the modules and constraints it installed before"
        }
    }
}
