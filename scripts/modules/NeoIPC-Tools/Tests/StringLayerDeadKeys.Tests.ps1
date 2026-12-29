#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate for Test-StringResourceLayers.ps1 dead-key detection.

.DESCRIPTION
    The checker flattens each string-resource YAML into dotted key paths and keeps three answers distinct: a
    key no report code references is DEAD and fails the gate; a key below a mapping the check cannot follow —
    indexed by a computed name, or handed on whole through an alias or a function parameter — is UNVERIFIED and
    reported, not failed; a key read through a literal chain is alive. A literal reference to one child must
    not spare its unreferenced siblings: sparing every sibling under a referenced mapping hides a dead key
    whenever that mapping is read only by literal child chains.

    These tests run the real script, as CI does (build.yml), against a synthetic repository root: a copy of
    the script under <root>/scripts with a minimal glossary.yaml and two reports, each with content/_sR.yaml
    and a .qmd. Nothing in the reports' real data is touched, and the following behaviours are separated:

      1. a key dead below a mapping whose only access is literal — must be reported dead;
      2. a key reached through a computed index on its mapping — must NOT be dead, and is reported as
         unverified because the checker cannot resolve the computed name;
      3. a key whose mapping is read as a whole and used through an alias or a function parameter — must NOT be
         dead, and is reported unverified, because the bare reference names no child the scan can follow;
      4. a key defined in one report and read only by another — must stay alive, because deadness is global.

    The checker prints a machine-readable summary (#dead-keys:, #unverified-keys:) that these tests read;
    the human "DEAD KEYS (…)" block stays for the CI log.

.LINK
    scripts/Test-StringResourceLayers.ps1
#>

BeforeAll {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $checker = Join-Path $repoRoot 'scripts' 'Test-StringResourceLayers.ps1'
    $hasYamlModule = [bool](Get-Module -ListAvailable -Name powershell-yaml)

    # A synthetic repo root the copied script resolves as its own parent, mirroring how it finds
    # repoRoot from $PSScriptRoot when run in place.
    function New-FixtureLine { param([string[]]$Text) ($Text -join "`n") + "`n" }
    function Write-FixtureFile {
        param([string]$Path, [string[]]$Text)
        $dir = Split-Path -Parent $Path
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        [System.IO.File]::WriteAllText($Path, (New-FixtureLine -Text $Text), [System.Text.UTF8Encoding]::new($false))
    }

    $root = $null
    $result = $null
    if ($hasYamlModule) {
        $root = Join-Path ([System.IO.Path]::GetTempPath()) ("stk-stringkeys-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $root -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root 'scripts') -Force | Out-Null
        Copy-Item -LiteralPath $checker -Destination (Join-Path $root 'scripts/Test-StringResourceLayers.ps1') -Force

        Write-FixtureFile -Path (Join-Path $root 'glossary.yaml') -Text @(
            'glossary_term: "Glossary label"',
            'glossary_other: "Other glossary label"')

        # Alpha: field.used is read literally; field.unused is never named and must be dead.
        # dyn is indexed by a computed name, so its two children are unverified, not dead.
        # aliased is read as a whole mapping and its children reached through the alias, so they are unverified too.
        # func_map is handed whole into a function that reads strings$key inside (the reconciliation_summary_rows
        # pattern), so its children are unverified too.
        # cross is defined here but read only by Beta, so it must stay alive.
        Write-FixtureFile -Path (Join-Path $root 'reports/Alpha-Report/content/_sR.yaml') -Text @(
            'field:',
            '  used: "Alpha field used"',
            '  unused: "Alpha field unused"',
            'dyn:',
            '  alpha: "Alpha dyn alpha"',
            '  beta: "Alpha dyn beta"',
            'aliased:',
            '  used: "Alpha aliased used"',
            '  unused: "Alpha aliased unused"',
            'func_map:',
            '  used: "Alpha func used"',
            '  unused: "Alpha func unused"',
            'cross: "Alpha cross label"')
        Write-FixtureFile -Path (Join-Path $root 'reports/Alpha-Report/index.qmd') -Text @(
            'value = sR$field$used',
            'sel = sR$dyn[[which]]',
            'handle = sR$aliased',
            'x = handle$used',
            'f = function(strings) strings$used',
            'y = f(sR$func_map)')

        Write-FixtureFile -Path (Join-Path $root 'reports/Beta-Report/content/_sR.yaml') -Text @(
            'field:',
            '  used: "Beta field used"',
            'cross: "Beta cross label"')
        Write-FixtureFile -Path (Join-Path $root 'reports/Beta-Report/index.qmd') -Text @(
            'v = sR$cross')

        $allow = Join-Path $root 'po'
        New-Item -ItemType Directory -Path $allow -Force | Out-Null
        Write-FixtureFile -Path (Join-Path $allow 'string-layer-allowlist.txt') -Text @('# no allowlist entries in the fixture')

        $out = & pwsh -NoProfile -File (Join-Path $root 'scripts/Test-StringResourceLayers.ps1') `
            -AllowlistPath (Join-Path $allow 'string-layer-allowlist.txt') 2>&1 | Out-String
        $code = $LASTEXITCODE
        $result = [pscustomobject]@{ Output = $out; ExitCode = $code }
    }

    function Get-Marker { param([string]$Output, [string]$Name)
        $m = [regex]::Match($Output, ('(?m)^#' + $Name + ':(.*)$'))
        if (-not $m.Success) { return $null }
        @($m.Groups[1].Value.Trim() -split ',' | Where-Object { $_ } | ForEach-Object { $_.Trim() })
    }
}

AfterAll {
    if ($root -and (Test-Path -LiteralPath $root)) { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
}

Describe 'Test-StringResourceLayers dead-key detection' {

    Context 'behaviours on a synthetic repository' -Skip:(-not (Get-Module -ListAvailable -Name powershell-yaml)) {

        It 'reports a key dead below a mapping that is only ever read literally' {
            # A literal read of field.used must not spare field.unused; a check that spares every sibling of a
            # referenced key lets this dead key through, so the summary must list it and the gate must fail.
            $dead = Get-Marker -Output $result.Output -Name 'dead-keys'
            $dead | Should -Not -BeNullOrEmpty
            $dead | Should -Contain 'field.unused'
            $result.ExitCode | Should -Be 1 -Because 'a dead key must fail the gate'
        }

        It 'does not flag a key reached through a computed index on its mapping, and says it is unverified' {
            # sR$dyn[[which]] can name any child of dyn at run time, so neither dyn child is dead; the check
            # reports them unverified. field.unused is the fixture's dead key, so its presence proves the dead
            # marker is real and the -contains guards below are not passing on an empty marker.
            $dead = Get-Marker -Output $result.Output -Name 'dead-keys'
            $unverified = Get-Marker -Output $result.Output -Name 'unverified-keys'
            $dead | Should -Contain 'field.unused'
            ($dead -contains 'dyn.alpha') | Should -BeFalse -Because 'sR$dyn[[which]] can name any child of dyn'
            $unverified | Should -Contain 'dyn.alpha'
            $unverified | Should -Contain 'dyn.beta'
        }

        It 'does not flag a child of a mapping read as a whole and used through an alias' {
            # handle = sR$aliased then handle$used: the scan sees only "aliased", never "aliased.used", so it
            # cannot prove aliased.unused dead and reports it unverified.
            $dead = Get-Marker -Output $result.Output -Name 'dead-keys'
            $unverified = Get-Marker -Output $result.Output -Name 'unverified-keys'
            $dead | Should -Contain 'field.unused'
            ($dead -contains 'aliased.unused') | Should -BeFalse -Because 'handle$used names aliased children the scan cannot follow'
            $unverified | Should -Contain 'aliased.unused'
        }

        It 'does not flag a child of a mapping handed whole into a function that reads it there' {
            # f(sR$func_map) then strings$used inside f: the whole reference names no child, so func_map.unused
            # is unverified, not dead. This is reconciliation_summary_rows(sR$`tbl-reconciliation-summary`).
            $dead = Get-Marker -Output $result.Output -Name 'dead-keys'
            $unverified = Get-Marker -Output $result.Output -Name 'unverified-keys'
            $dead | Should -Contain 'field.unused'
            ($dead -contains 'func_map.unused') | Should -BeFalse -Because 'the mapping is passed whole into a function that reads its keys'
            $unverified | Should -Contain 'func_map.unused'
        }

        It 'keeps a key alive that is read only by another report' {
            # cross is defined in both reports and only Beta reads it. Deadness is global, so neither copy dies;
            # field.unused is dead in the same run, so the dead marker is real and this guards cross against it.
            $dead = Get-Marker -Output $result.Output -Name 'dead-keys'
            $dead | Should -Contain 'field.unused'
            ($dead -contains 'cross') | Should -BeFalse
        }
    }

    Context 'the human report stays readable' -Skip:(-not (Get-Module -ListAvailable -Name powershell-yaml)) {
        It 'keeps the DEAD KEYS header with a count' {
            $result.Output | Should -Match 'DEAD KEYS \(\d+ key'
        }

        It 'names the mapping and the code line that makes an unverified key undecidable' {
            # So a reader can decide, the report prints each opaque mapping and the code line that makes it so —
            # a computed index, or a whole mapping passed on by name — not merely the mapping names and counts.
            $result.Output | Should -Match 'UNVERIFIED KEYS'
            $result.Output | Should -Match 'index\.qmd:\d'
        }
    }
}
