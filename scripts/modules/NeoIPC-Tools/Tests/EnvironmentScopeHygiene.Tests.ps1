#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate rejecting process-environment writes outside the scoping helper.

.DESCRIPTION
    A script run in-process shares its environment with the calling session, so a bare `$env:X = ...` or a
    direct `[Environment]::SetEnvironmentVariable(..., 'Process')` outlives the script: credentials stay in
    the session for every later child process, and a leftover setting silently changes how a later command
    runs. `Use-ScopedEnvironment` (Public/EnvironmentScoping.ps1) is the one place allowed to write the
    process environment, because it restores the caller's state in a `finally` — including removal, which
    `$null` does not give. Forbidden spellings the gate hunts: `$env:` assignments (braced and appended
    included), `SetEnvironmentVariable` on `[Environment]` or its fully qualified `[System.Environment]`,
    and provider writes (`Set-Item`, `New-Item`, `Remove-Item` on an `env:` path).

    The gate parses each tracked script under `scripts/` and searches its syntax tree, never its text: a
    help block or comment merely naming `$env:` must not trip it, and an assignment it forbids must not
    hide. Test scripts are excluded, since a test that provisions a variable for the code under test owns
    its own save and restore. That the scanner actually finds each forbidden idiom is asserted in its own
    tests, and that the exemption does work — the helper's own file would not pass unexempted.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/EnvironmentScopeHygiene.Tests.ps1
#>

BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    # The one file allowed to write the process environment, repo-relative with forward slashes.
    $script:ExemptPaths = @('scripts/modules/NeoIPC-Tools/Public/EnvironmentScoping.ps1')

    # One finding per forbidden write, named by what it is so the gate text reads without the source open.
    # What this cannot see: a call through a type or command name held in a variable
    # (`$t::SetEnvironmentVariable(...)`) and an env: path computed at run time. Both reach the same effect;
    # the gate stops at direct syntax rather than pretending to chase what a determined writer hides.
    function Find-EnvironmentWrites([System.Management.Automation.Language.Ast]$Root) {
        $found = [System.Collections.Generic.List[string]]::new()
        $candidates = $Root.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.AssignmentStatementAst] -or
            $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -or
            $node -is [System.Management.Automation.Language.CommandAst]
        }, $true)
        foreach ($node in $candidates) {
            if ($node -is [System.Management.Automation.Language.AssignmentStatementAst]) {
                $targets = switch ($node.Left) {
                    { $_ -is [System.Management.Automation.Language.VariableExpressionAst] } { @($_) }
                    { $_ -is [System.Management.Automation.Language.ArrayLiteralAst] } {
                        @($_.Elements | Where-Object { $_ -is [System.Management.Automation.Language.VariableExpressionAst] })
                    }
                    default { @() }
                }
                foreach ($target in $targets) {
                    if ($target.VariablePath -imatch '^env:') {
                        $found.Add("$($node.Extent.StartLineNumber): `$env assignment")
                    }
                }
            } elseif (
                $node.Expression -is [System.Management.Automation.Language.TypeExpressionAst] -and
                ($node.Expression.TypeName.Name -split '\.')[-1] -ieq 'Environment' -and
                $node.Member -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                $node.Member.Value -ieq 'SetEnvironmentVariable'
            ) {
                $found.Add("$($node.Extent.StartLineNumber): SetEnvironmentVariable")
            } elseif (
                $node -is [System.Management.Automation.Language.CommandAst] -and
                $node.GetCommandName() -imatch '^(Set-Item|si|New-Item|ni|Remove-Item|ri|Set-Variable|sv)$' -and
                @($node.CommandElements | Where-Object {
                    ($_ -is [System.Management.Automation.Language.StringConstantExpressionAst] -or
                     $_ -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) -and
                    $_.Value -imatch '^env:'
                }).Count -gt 0
            ) {
                $found.Add("$($node.Extent.StartLineNumber): $($node.GetCommandName()) on env:")
            }
        }
        return $found
    }

    function Get-TrackedScriptPath {
        # Tracked files only, so local scratch and build output stay out of the gate's reach; -N-added new
        # files count. Paths come back repo-relative with forward slashes. The index lists the files while
        # their contents are read from disk: on CI the checkout makes the two identical, but mid-
        # development a fix that stands only on disk passes, and a stage of the index not yet on disk
        # cannot be parsed at all.
        $raw = & git -C $script:RepoRoot ls-files -z -- 'scripts/*.ps1' 'scripts/*.psm1' `
            ':(exclude)*/Tests/*' ':(exclude)*.Tests.ps1'
        if ($LASTEXITCODE -ne 0) { throw "git ls-files failed with exit code $LASTEXITCODE" }
        # The index can hold a path the working tree does not carry (`git add -N` later deleted, a sparse
        # checkout); such an entry has no working-tree content to scan, and reading it would only report a
        # parse error, so the listing stays with the files the check can actually read.
        @($raw -split "`0" | Where-Object {
            $_ -ne '' -and
            (Test-Path -LiteralPath (Join-Path $script:RepoRoot ($_ -replace '/', [System.IO.Path]::DirectorySeparatorChar)))
        })
    }
}

Describe 'Environment-scope hygiene' -Skip:(-not (Get-Command git -ErrorAction SilentlyContinue)) {
    It 'flags a bare $env: assignment' {
        $ast = [System.Management.Automation.Language.Parser]::ParseInput('$env:NEOIPC_GATE_PROBE = ''x''', [ref]$null, [ref]$null)
        # Counts, not piped collections: an empty scan pipes nothing, and `Should` then binds no input.
        (Find-EnvironmentWrites $ast).Count | Should -Be 1 -Because 'a bare assignment writes the caller''s environment'
    }

    It 'flags a braced ${env:} assignment' {
        $ast = [System.Management.Automation.Language.Parser]::ParseInput('${env:NEOIPC_GATE_PROBE} = ''x''', [ref]$null, [ref]$null)
        (Find-EnvironmentWrites $ast).Count | Should -Be 1
    }

    It 'flags an appending assignment to an environment variable' {
        $ast = [System.Management.Automation.Language.Parser]::ParseInput('$env:PATH += ''C:\probe''', [ref]$null, [ref]$null)
        (Find-EnvironmentWrites $ast).Count | Should -Be 1
    }

    It 'flags a direct SetEnvironmentVariable call' {
        $ast = [System.Management.Automation.Language.Parser]::ParseInput(
            '[Environment]::SetEnvironmentVariable(''NEOIPC_GATE_PROBE'', ''x'', ''Process'')', [ref]$null, [ref]$null)
        (Find-EnvironmentWrites $ast).Count | Should -Be 1
    }

    It 'flags the fully qualified SetEnvironmentVariable call' {
        $ast = [System.Management.Automation.Language.Parser]::ParseInput(
            '[System.Environment]::SetEnvironmentVariable(''NEOIPC_GATE_PROBE'', ''x'', ''Process'')', [ref]$null, [ref]$null)
        (Find-EnvironmentWrites $ast).Count | Should -Be 1 -Because 'the qualified spelling writes the same process environment'
    }

    It 'flags provider writes to env: paths' {
        $writes = @(
            'Set-Item -Path ''env:NEOIPC_GATE_PROBE'' -Value ''x'''
            'Set-Item ''Env:NEOIPC_GATE_PROBE'' ''x'''
            'New-Item -Path ''env:NEOIPC_GATE_PROBE'' -Value ''x'''
            'Remove-Item -LiteralPath ''Env:NEOIPC_GATE_PROBE'''
        )
        foreach ($write in $writes) {
            $ast = [System.Management.Automation.Language.Parser]::ParseInput($write, [ref]$null, [ref]$null)
            (Find-EnvironmentWrites $ast).Count | Should -Be 1 -Because "the provider write '$write' reaches the process environment"
        }
    }

    It 'flags Set-Variable on an env: scope name' {
        $ast = [System.Management.Automation.Language.Parser]::ParseInput(
            'Set-Variable -Name ''env:NEOIPC_GATE_PROBE'' -Value ''x''', [ref]$null, [ref]$null)
        (Find-EnvironmentWrites $ast).Count | Should -Be 1 -Because 'Set-Variable binds the same provider variable an assignment would'
    }

    It 'leaves reads alone' {
        $ast = [System.Management.Automation.Language.Parser]::ParseInput(@'
$read = $env:NEOIPC_GATE_PROBE
$viaNet = [Environment]::GetEnvironmentVariable('NEOIPC_GATE_PROBE', 'Process')
'@, [ref]$null, [ref]$null)
        (Find-EnvironmentWrites $ast).Count | Should -Be 0
    }

    It 'exempts exactly the helper, and the exemption does work' {
        $script:ExemptPaths | Should -HaveCount 1
        $helperPath = Join-Path $script:RepoRoot ($script:ExemptPaths[0] -replace '/', [System.IO.Path]::DirectorySeparatorChar)
        $helperAst = [System.Management.Automation.Language.Parser]::ParseFile($helperPath, [ref]$null, [ref]$null)
        (Find-EnvironmentWrites $helperAst).Count | Should -BeGreaterOrEqual 1 -Because 'the helper owns the idiom, so the exemption must be load-bearing'
    }

    It 'no script under scripts/ writes the process environment outside the helper' {
        $report = [System.Collections.Generic.List[string]]::new()
        foreach ($relativePath in Get-TrackedScriptPath) {
            if ($relativePath -in $script:ExemptPaths) { continue }
            $fullPath = Join-Path $script:RepoRoot ($relativePath -replace '/', [System.IO.Path]::DirectorySeparatorChar)
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($fullPath, [ref]$null, [ref]$parseErrors)
            # A file the parser rejects cannot be scanned for writes; saying so keeps a syntax error from
            # silencing the gate.
            if ($parseErrors) {
                $report.Add("$relativePath`: unreadable ($($parseErrors.Count) parse error(s))")
                continue
            }
            foreach ($finding in Find-EnvironmentWrites $ast) {
                $report.Add("$relativePath`:$finding")
            }
        }
        ($report -join [Environment]::NewLine) |
            Should -BeExactly '' -Because 'only Use-ScopedEnvironment restores the caller''s environment; a bare write leaks credentials and settings into the session'
    }
}
