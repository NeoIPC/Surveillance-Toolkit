#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate on the reports' text files being known to the translation.

.DESCRIPTION
    po4a translates only the files that po/reports.po4a.cfg names. A text file that no entry names
    never reaches Weblate, and nothing says so: the reports fall back to the English file where a
    language has none, so its text prints in English in every language.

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
