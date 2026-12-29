#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate on the reports' text files and strings being known to the translation.

.DESCRIPTION
    po4a translates only the files that po/reports.po4a.cfg names, and of a YAML file only the values of
    the keys that its entry lists. A text file that no entry names, or a key that none lists, never
    reaches Weblate, and nothing says so: the reports fall back to the English text where a language has
    none, so it prints in English in every language.

    The files `_methods*.Rmd` and `_introduction-list.qmd` of the Partner and the Reference Report are
    left out here and there. They hold code alone, which prints strings of the YAML layers.
#>

BeforeAll {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:Entries = @(Get-Content -LiteralPath (Join-Path $repoRoot 'po' 'reports.po4a.cfg') |
            Where-Object { $_.StartsWith('[type: text] ') } |
            ForEach-Object {
                $words = $_.Substring('[type: text] '.Length) -split ' '
                [pscustomobject]@{ Source = $words[0]; Target = $words[1] }
            })
    $script:Texts = @(foreach ($folder in Get-ChildItem -Path (Join-Path $repoRoot 'reports' '*' 'content'),
            (Join-Path $repoRoot 'reports' '*' 'en') -Directory) {
            Get-ChildItem -LiteralPath $folder.FullName -File |
                Where-Object {
                    $_.Extension -in '.Rmd', '.qmd' -and
                    $_.Name -notlike '_methods*.Rmd' -and $_.Name -cne '_introduction-list.qmd'
                } |
                ForEach-Object { [System.IO.Path]::GetRelativePath($repoRoot, $_.FullName).Replace('\', '/') }
        })
}

Describe 'The text files of the reports' {
    It 'are each named by the translation''s configuration, once' {
        $script:Texts.Count | Should -BeGreaterThan 90
        @($script:Texts | Where-Object { $_ -cnotin $script:Entries.Source }) | Should -BeNullOrEmpty
        @($script:Entries.Source | Group-Object -CaseSensitive | Where-Object Count -GT 1) | Should -BeNullOrEmpty
    }

    It 'exist where the configuration names them' {
        @($script:Entries.Source | Where-Object { $_ -cnotin $script:Texts }) | Should -BeNullOrEmpty
    }

    It 'are translated into the folder from which a report reads its language' {
        foreach ($entry in $script:Entries) {
            $expected = $entry.Source -creplace '/content/', '/content.$lang/' -creplace '/en/', '/$lang/'
            $entry.Target | Should -BeExactly ('$lang:' + $expected)
        }
    }
}

Describe 'The string resources of the reports' {
    BeforeAll {
        Import-Module powershell-yaml -ErrorAction Stop

        # The keys of a YAML node and of everything beneath it that stand at a text.
        function script:Get-TextKey {
            param($Node)

            if ($Node -is [System.Collections.IDictionary]) {
                foreach ($key in $Node.Keys) {
                    $value = $Node[$key]
                    if ($value -is [string] -or @($value).Where({ $_ -is [string] })) { "$key" }
                    Get-TextKey $value
                }
            } elseif ($Node -is [System.Collections.IList]) {
                foreach ($item in $Node) { Get-TextKey $item }
            }
        }

        $script:YamlEntries = @(Get-Content -LiteralPath (Join-Path $repoRoot 'po' 'reports.po4a.cfg') |
                Where-Object { $_ -match "^\[type: yaml\] (?<Source>\S+) .*-o keys='(?<Keys>[^']*)'" -and $_ -notmatch '#\s*manual-keys' } |
                ForEach-Object { [pscustomobject]@{ Source = $Matches.Source; Keys = $Matches.Keys -split ' ' } })
    }

    It 'have each key with a text in the list of the translation''s configuration' {
        $script:YamlEntries.Source | Should -Contain 'reports/common.yaml'
        foreach ($report in 'Partner-Report', 'Reference-Report') {
            $script:YamlEntries.Source | Should -Contain "reports/$report/content/_sR.yaml"
        }
        foreach ($entry in $script:YamlEntries) {
            $keys = @(Get-TextKey (Get-Content -LiteralPath (Join-Path $repoRoot $entry.Source) -Raw | ConvertFrom-Yaml))
            $keys | Should -Not -BeNullOrEmpty -Because $entry.Source
            @($keys | Where-Object { $_ -cnotin $entry.Keys } | Sort-Object -Unique) |
                Should -BeNullOrEmpty -Because "scripts/Update-Po4aYamlKeys.ps1 lists every key of $($entry.Source)"
        }
    }
}
