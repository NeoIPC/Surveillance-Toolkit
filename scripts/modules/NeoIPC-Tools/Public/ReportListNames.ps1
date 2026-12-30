#Requires -Version 7.6
# The names that the reports print for the entries of NeoIPC's lists, in the reports' languages. A calculated dataset
# holds them in English, and one dataset is printed in several languages, so the reports translate them as they print.

function Export-NeoIPCReportListName {
    <#
    .SYNOPSIS
        Write the translated names of the lists' entries for the reports, one file for each language.
    .DESCRIPTION
        Writes reports/common/list-names.<language>.yaml for every language that has a catalogue of one of the lists,
        such as po/antibiotics.<language>.po. The file holds a mapping for each list, from the key by which the reports
        look a name up to the name in the language: "antibiotics" from the code of a substance or of its ATC group, and
        "infectious_agents" from the English name of an infectious agent, a synonym, a taxon, or a complex, of a
        reporting group, or of a value of the Gram reaction or the oxygen requirement.

        A name that its catalogue does not translate, or translates as itself, is left out, and the report then prints
        the dataset's own. The files are build output: git ignores them, Invoke-Localization.ps1 writes them, and the
        reporting image keeps them with the rest of reports/common.
    .PARAMETER ListDirectory
        The directory of the lists. Default: the repository's metadata/common.
    .PARAMETER PoDirectory
        The directory of the catalogues. Default: the repository's po directory.
    .PARAMETER OutputDirectory
        The directory to write to. Default: the repository's reports/common.
    .PARAMETER WhatIf
        Names each file that would be written, without writing any. The summary still comes out.
    .PARAMETER Confirm
        Asks before each file is written: -Confirm asks every time, -Confirm:$false never.
    .OUTPUTS
        For each language and list, a NeoIPC.ReportListName object { Language; List; Names; Untranslated; Path }: how
        many names the file holds, and the English names that the catalogue does not translate yet.
    .EXAMPLE
        Export-NeoIPCReportListName | Where-Object Untranslated

        Writes the files and shows the languages in which names are missing.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('NeoIPC.ReportListName')]
    param(
        [string]$ListDirectory = (Join-Path $PSScriptRoot '..' '..' '..' '..' 'metadata' 'common'),
        [string]$PoDirectory = (Join-Path $PSScriptRoot '..' '..' '..' '..' 'po'),
        [string]$OutputDirectory = (Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports' 'common')
    )

    $lists = @(Get-NeoIPCReportNameList -ListDirectory (Resolve-Path -LiteralPath $ListDirectory -ErrorAction Stop).Path)
    $po = (Resolve-Path -LiteralPath $PoDirectory -ErrorAction Stop).Path
    $target = (Resolve-Path -LiteralPath $OutputDirectory -ErrorAction Stop).Path

    $languages = @(foreach ($list in $lists) {
            $pattern = '^' + [regex]::Escape($list.Catalogue) + '\.(?<language>[^.]+)\.po$'
            foreach ($file in Get-ChildItem -LiteralPath $po -Filter "$($list.Catalogue).*.po" -File) {
                $match = [regex]::Match($file.Name, $pattern)
                if ($match.Success) { $match.Groups['language'].Value }
            }
        }) | Sort-Object -Unique -CaseSensitive

    foreach ($language in $languages) {
        $path = Join-Path $target "list-names.$language.yaml"
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add('# Written by scripts/Invoke-Localization.ps1 from the lists under metadata/common and their catalogues under po.')
        $summary = foreach ($list in $lists) {
            $map = Get-NeoIPCPoTranslationMap -Path (Join-Path $po "$($list.Catalogue).$language.po") -IncludeIdentical
            $names = [System.Collections.Generic.List[string]]::new()
            $untranslated = [System.Collections.Generic.List[string]]::new()
            foreach ($key in $list.Entry.Keys) {
                $english = [string]$list.Entry[$key]
                if (-not $map.Contains($english)) { $untranslated.Add($english) }
                elseif ([string]$map[$english] -cne $english) {
                    $names.Add("  $(ConvertTo-NeoIPCYamlQuoted -Text $key): $(ConvertTo-NeoIPCYamlQuoted -Text ([string]$map[$english]))")
                }
            }
            # A mapping without an entry would read as null.
            $lines.Add("$(ConvertTo-NeoIPCYamlQuoted -Text $list.Name):$(if ($names.Count -eq 0) { ' {}' })")
            $lines.AddRange($names)
            [pscustomobject]@{
                PSTypeName   = 'NeoIPC.ReportListName'
                Language     = $language
                List         = $list.Name
                Names        = $names.Count
                Untranslated = $untranslated.ToArray()
                Path         = $path
            }
        }
        $yaml = ($lines -join "`n") + "`n"
        # The reports read the file with R's yaml, which types a plain scalar otherwise than PowerShell's reader does.
        $findings = @(Get-NeoIPCYamlPortabilityFinding -Text $yaml -StringsOnly)
        if ($findings.Count -gt 0) {
            throw "The names for '$language' would be written outside the portable subset of YAML 1.2.2: $(($findings | ForEach-Object { "$($_.Location): $($_.Message)" }) -join ' ')"
        }
        if ($PSCmdlet.ShouldProcess($path, 'Write the names of the lists')) {
            Write-NeoIPCTextFile -Path $path -Text $yaml
        }
        $summary
    }
}
