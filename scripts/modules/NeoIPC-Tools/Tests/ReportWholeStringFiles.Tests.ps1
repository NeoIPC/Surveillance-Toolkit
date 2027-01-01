#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate on the translation entries of the string files that a report reads in one language alone.

.DESCRIPTION
    A printed date takes its order from one string of reports/common-basics.yaml and its month from
    another, and the notice on a report's translation joins several strings of
    reports/translation-notice.yaml. po4a writes a language's file from 80 % of its strings on unless
    the entry in po/reports.po4a.cfg says otherwise, so with a few missing, a report would print a date
    or the notice in two languages. The `--keep 100` of the two entries has po4a write such a file only
    for a language that has all of its strings; every other language prints them in English. An unlisted
    key, which po4a's YAML module passes over without a word, would leave its string English in a file
    that counts as complete.

    How the reports read the files is tested in reports/tests/testthat/test-string-cascade.R.
#>

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
}

Describe 'The strings of <_>' -ForEach 'common-basics', 'translation-notice' {
    BeforeAll {
        $script:Name = $_
        $script:Entry = @(Get-Content -LiteralPath (Join-Path $script:RepoRoot 'po' 'reports.po4a.cfg') |
                Where-Object { $_.StartsWith("[type: yaml] reports/$script:Name.yaml ") })
        $script:GitIgnore = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'reports' '.gitignore')

        # The keys of every level, as po4a's YAML module has to be told them.
        $script:Keys = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
        $pending = [System.Collections.Generic.Stack[object]]::new()
        $pending.Push((Get-Content -LiteralPath (Join-Path $script:RepoRoot 'reports' "$script:Name.yaml") -Raw |
                    ConvertFrom-Yaml -ErrorAction Stop))
        while ($pending.Count -gt 0) {
            $node = $pending.Pop()
            foreach ($key in $node.Keys) {
                $null = $script:Keys.Add($key)
                if ($node[$key] -is [System.Collections.IDictionary]) { $pending.Push($node[$key]) }
            }
        }
    }

    It 'reach a report in a language that has all of them, and in no other' {
        $script:Entry | Should -HaveCount 1
        $script:Entry[0] | Should -Match 'opt:"--keep 100"'
    }

    It 'are all listed in their entry, since po4a passes over a key it is not told' {
        $listed = [regex]::Match($script:Entry[0], "opt:`"-o keys='([^']*)'`"").Groups[1].Value -split ' '
        @($listed | Sort-Object -Unique) | Should -Be @($script:Keys | Sort-Object -Unique)
    }

    It 'stay out of git where po4a generates them' {
        $script:Entry[0] | Should -Match ([regex]::Escape(" `$lang:reports/$script:Name.`$lang.yaml "))
        $script:GitIgnore | Should -Contain "$script:Name.*.yaml"
    }
}
