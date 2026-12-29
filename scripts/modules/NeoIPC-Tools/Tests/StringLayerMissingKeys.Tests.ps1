#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate for Test-StringResourceLayers.ps1 missing-key detection.

.DESCRIPTION
    A string a report reads and nobody defines prints as empty text at run time, so an undefined key path in
    report code must fail the gate. The check builds a reference map from report code (sR accessor chains) and
    a defined-key set per report (shared layers plus the report's own _sR.yaml), then reports a referenced key
    path that no accessible layer of the owning report defines.

    These tests run the real script against a synthetic repository root: a copy of the script under
    <root>/scripts with a minimal glossary.yaml and two reports, each with content/_sR.yaml and an index.qmd,
    plus a shared file under reports/common/. They read the machine-readable #missing-keys: and
    #cannot-tell-keys: summaries the checker prints. They cover, besides the two invented keys that must be
    reported missing, the reads that resolve with no string leaf of their own: a whole mapping, a number, a
    list, the code's own run-time assignment, a glossary term's derived sentence-case label "<term>_sc", and a
    key named only in a comment — none of these is missing. A shared reference to a key only some reports
    define is cannot-tell, not missing.

    By default the gate runs against the repository's own scripts/Test-StringResourceLayers.ps1. Point the
    STK_CHECKER environment variable at another copy of that script to run the gate against it instead; that
    is how these tests are shown to fail before the check is repaired.

.LINK
    scripts/Test-StringResourceLayers.ps1
#>

BeforeAll {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $checker = if ($env:STK_CHECKER) { $env:STK_CHECKER } else { Join-Path $repoRoot 'scripts' 'Test-StringResourceLayers.ps1' }
    $hasYamlModule = [bool](Get-Module -ListAvailable -Name powershell-yaml)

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
        $root = Join-Path ([System.IO.Path]::GetTempPath()) ("stk-missingkeys-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $root -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root 'scripts') -Force | Out-Null
        Copy-Item -LiteralPath $checker -Destination (Join-Path $root 'scripts/Test-StringResourceLayers.ps1') -Force

        # glossary.yaml holds the term antibiotics, whose derived sentence-case label antibiotics_sc is read
        # soundly, and a slip antibiotic_sc whose base term does not exist. Both glossary terms are also read
        # at their base name below, so no glossary leaf is left unread and dead.
        Write-FixtureFile -Path (Join-Path $root 'glossary.yaml') -Text @(
            'glossary_term: "Glossary label"',
            'antibiotics: "Antibiotics"')

        # Alpha defines field.used, the mapping tbl (children a, b), a number, a list, and a key the shared
        # code reads that no other report defines. Its code reads them, plus two paths defined nowhere
        # (ghost_top at the top level, tbl.ghost_child below a defined mapping), the derived label and a slip
        # for it, a run-time assignment, and a comment naming an undefined key. Every defined string leaf
        # (tbl$a, tbl$b, and both glossary bases) has a reader, so a missing key is the only thing left that
        # can fail the gate here.
        Write-FixtureFile -Path (Join-Path $root 'reports/Alpha-Report/content/_sR.yaml') -Text @(
            'field:',
            '  used: "Alpha field used"',
            'tbl:',
            '  a: "Alpha tbl a"',
            '  b: "Alpha tbl b"',
            'signature_offset: 3.25',
            'content:',
            '  - "Alpha content one"',
            '  - "Alpha content two"',
            'only_alpha: "Alpha only key"')
        Write-FixtureFile -Path (Join-Path $root 'reports/Alpha-Report/index.qmd') -Text @(
            'x = sR$field$used',
            'y = sR$tbl',
            'z = sR$ghost_top',
            'w = sR$tbl$ghost_child',
            'so = sR$signature_offset',
            'ct = sR$content',
            'gt = sR$glossary_term',
            'ab = sR$antibiotics',
            'ta = sR$tbl$a',
            'tb = sR$tbl$b',
            'sc_ok = sR$antibiotics_sc',
            'sc_slip = sR$antibiotic_sc',
            'sR$runtime_set <- "set at run time"',
            'u = sR$runtime_set',
            '# a comment names sR$commented_key, defined nowhere')

        # Beta reads only a key it defines, so it contributes nothing to cannot-tell or missing.
        Write-FixtureFile -Path (Join-Path $root 'reports/Beta-Report/content/_sR.yaml') -Text @(
            'note: "Beta note"')
        Write-FixtureFile -Path (Join-Path $root 'reports/Beta-Report/index.qmd') -Text @(
            'v = sR$note')

        # Shared code reads only_alpha, which only Alpha defines — cannot tell which report renders it.
        Write-FixtureFile -Path (Join-Path $root 'reports/common/_shared.R') -Text @(
            'shared = sR$only_alpha')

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

Describe 'Test-StringResourceLayers missing-key detection' {

    Context 'behaviours on a synthetic repository' -Skip:(-not (Get-Module -ListAvailable -Name powershell-yaml)) {

        It 'reports a top-level key that code reads and no layer defines' {
            $missing = Get-Marker -Output $result.Output -Name 'missing-keys'
            $missing | Should -Not -BeNullOrEmpty -Because 'sR$ghost_top is read but defined nowhere'
            $missing | Should -Contain 'Alpha-Report:ghost_top'
        }

        It 'reports a child of a defined mapping that the mapping does not define' {
            $missing = Get-Marker -Output $result.Output -Name 'missing-keys'
            $missing | Should -Contain 'Alpha-Report:tbl.ghost_child'
        }

        It 'does not report a defined literal read or a whole-mapping read' {
            $missing = Get-Marker -Output $result.Output -Name 'missing-keys'
            $missing | Should -Contain 'Alpha-Report:ghost_top' -Because 'the check fires on this run, so its silence on the keys below is meaningful'
            ($missing -contains 'Alpha-Report:field.used') | Should -BeFalse -Because 'field.used is defined and read literally'
            ($missing -contains 'Alpha-Report:tbl') | Should -BeFalse -Because 'tbl is defined and read as a whole mapping'
            ($missing -contains 'Beta-Report:note') | Should -BeFalse -Because 'Beta reads a key it defines'
        }

        It 'reports the sentence-case slip but spares the derived label whose glossary term exists' {
            $missing = Get-Marker -Output $result.Output -Name 'missing-keys'
            ($missing -contains 'Alpha-Report:antibiotics_sc') | Should -BeFalse -Because 'antibiotics is a glossary term, so sR$antibiotics_sc is derived at run time'
            $missing | Should -Contain 'Alpha-Report:antibiotic_sc' -Because 'antibiotic is no glossary term, so sR$antibiotic_sc renders empty'
        }

        It 'does not report reads of a number or a list the report defines' {
            $missing = Get-Marker -Output $result.Output -Name 'missing-keys'
            $missing | Should -Contain 'Alpha-Report:ghost_top' -Because 'the check fires on this run, so its silence on the keys below is meaningful'
            ($missing -contains 'Alpha-Report:signature_offset') | Should -BeFalse -Because 'a number is defined for whoever reads it'
            ($missing -contains 'Alpha-Report:content') | Should -BeFalse -Because 'a list is defined for whoever reads it'
        }

        It 'does not report a key the code assigns at run time' {
            $missing = Get-Marker -Output $result.Output -Name 'missing-keys'
            $missing | Should -Contain 'Alpha-Report:ghost_top' -Because 'the check fires on this run, so its silence on the key below is meaningful'
            ($missing -contains 'Alpha-Report:runtime_set') | Should -BeFalse -Because 'the code sets sR$runtime_set itself, no layer need define it'
        }

        It 'does not report a key named only in a comment' {
            $missing = Get-Marker -Output $result.Output -Name 'missing-keys'
            $missing | Should -Contain 'Alpha-Report:ghost_top' -Because 'the check fires on this run, so its silence on the key below is meaningful'
            ($missing -contains 'Alpha-Report:commented_key') | Should -BeFalse -Because 'a comment names no key the code reads'
        }

        It 'reports shared code that reads a key only some reports define as cannot-tell, not missing' {
            $cannotTell = Get-Marker -Output $result.Output -Name 'cannot-tell-keys'
            $missing = Get-Marker -Output $result.Output -Name 'missing-keys'
            $cannotTell | Should -Contain 'only_alpha' -Because 'shared code reads only_alpha, which only Alpha defines'
            ($missing -contains 'Alpha-Report:only_alpha') | Should -BeFalse -Because 'Alpha defines only_alpha, so it is not missing for Alpha'
            (@($missing | Where-Object { $_ -like '*only_alpha*' }).Count) | Should -Be 0 -Because 'cannot-tell is not a failure'
        }

        It 'fails the gate on a missing key' {
            $missing = Get-Marker -Output $result.Output -Name 'missing-keys'
            $dead = Get-Marker -Output $result.Output -Name 'dead-keys'
            $missing | Should -Not -BeNullOrEmpty -Because 'the fixture reads keys no layer defines'
            @($dead).Count | Should -Be 0 -Because 'no defined string leaf is left unread, so a dead key cannot be what fails the run'
            $result.ExitCode | Should -Be 1 -Because 'a key read by report code but defined nowhere must fail the check'
        }
    }
}
