#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester gate on the captions that Asciidoctor writes into a translated protocol.

.DESCRIPTION
    A translated protocol includes doc/locale/attributes-<language>.adoc, whose attributes name what Asciidoctor
    writes itself: "Table", "Figure", "Note", and the like. po4a writes the protocol in a language as soon as enough
    of its catalogue is translated, and the build of a language without that file fails. So the file has to be there
    for every language of po/documentation.po4a.cfg, however little of it is translated.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ProtocolCaptions.Tests.ps1
#>

BeforeDiscovery {
    $root = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $line = Get-Content -LiteralPath (Join-Path $root 'po' 'documentation.po4a.cfg') |
        Where-Object { $_ -match '^\[po4a_langs\]' } | Select-Object -First 1
    $languages = @(($line -replace '^\[po4a_langs\]').Trim() -split '\s+' | Where-Object { $_ })
    if ($languages.Count -eq 0) { throw 'po/documentation.po4a.cfg names no language, so this gate is inspecting nothing.' }
}

Describe 'The captions of the protocol in <_>' -ForEach $languages {
    BeforeAll {
        $directory = Join-Path $PSScriptRoot '..' '..' '..' '..' 'doc' 'locale'
        $script:path = Join-Path $directory "attributes-$_.adoc"
        # The names in their order, a conditional one with its condition, so that a file that sets an attribute the
        # author of a document left out differs as well. Asciidoctor's own Turkish file keeps 5 attributes as comments,
        # which leaves their English text: such a line counts as an attribute that is left out on purpose.
        function script:Get-Caption([string]$LiteralPath) {
            foreach ($text in Get-Content -LiteralPath $LiteralPath) {
                if ($text -cmatch '^(//)?(ifdef::[\w-]+\[)?:([\w-]+):\s*(.*?)(\])?$') {
                    [pscustomobject]@{ Name = "$($Matches[2])$($Matches[3])"; Text = $Matches[4]; LeftOut = [bool]$Matches[1] }
                }
                elseif (-not $text.StartsWith('//')) {
                    [pscustomobject]@{ Name = "no attribute: '$text'"; Text = ''; LeftOut = $false }
                }
            }
        }
        $script:english = @(Get-Caption (Join-Path $directory 'attributes-en.adoc'))
    }

    It 'has a file' {
        $script:path | Should -Exist
    }

    It 'has the attributes of the English file, each with a text' {
        $captions = @(Get-Caption $script:path)
        $captions.Name | Should -BeExactly $script:english.Name
        @($captions | Where-Object { -not $_.LeftOut -and -not $_.Text }).Name | Should -BeNullOrEmpty
    }
}
