#Requires -Version 7.6
# NeoIPC metadata pipeline — antibiotic translation catalogue generator (public). Builds po/antibiotics.pot from
# the canonical antibiotic sources and msgmerge-updates the existing per-locale catalogues. The private machinery
# (string collection, bare-msgid PO read/write/merge) lives in Private/AntibioticTranslation.ps1.

function Export-NeoIPCAntibioticTranslation {
    <#
    .SYNOPSIS
        Generate po/antibiotics.pot (and update the existing po/antibiotics.<locale>.po) from the antibiotic sources.
    .DESCRIPTION
        The antibiotic domain is translated in its own bilingual gettext component, keyed by the English string
        (bare msgid, no msgctxt — read by Get-NeoIPCPoTranslationMap, like po4a's infectious_agents catalogue). This
        cmdlet collects the full translatable surface — substance names (+ shortName/formName/description where the
        source carries them), the ATC group name/shortName (that source carries no description), the AWaRe group
        name/shortName/description, the ATC5/WHO_AWARE group-set name/description, and the printed-list UI labels
        (ListElements.csv) — de-duplicates it, and:

          - writes the template po/<PoBaseName>.pot (all msgstr empty);
          - for every EXISTING po/<PoBaseName>.<locale>.po, msgmerge-updates it (msgid set + order from the sources;
            each existing msgstr + fuzzy flag preserved by msgid; strings dropped from the sources become obsolete;
            new strings get an empty msgstr). New locales are NOT created here. This catalogue is not hosted on
            Weblate — its CC BY-NC-SA 3.0 IGO licence is not free, which Hosted Weblate's free plan requires — so
            nothing adds a language automatically: add the .po by hand (or copy the .pot) and this cmdlet maintains
            it from then on.

        Pure file processing — no DHIS2 API. Both the .pot and each updated .po are msgfmt-validated (best-effort;
        a warning, never a hard failure, when gettext is unavailable). ATC/AWaRe content is reproduced under WHO
        attribution (see antibiotics/README.md); keying by the English name keeps WHO ATC *codes* out of the PO.
    .PARAMETER SubstancePath
        The substance source CSV. Defaults to the repository file under metadata/common/antibiotics/.
    .PARAMETER GroupPath
        The ATC group source CSV. Defaults to the repository file under metadata/common/antibiotics/.
    .PARAMETER AwareGroupPath
        The AWaRe group source CSV. Defaults to the repository file under metadata/common/antibiotics/.
    .PARAMETER ListElementsPath
        The printed-list UI label source CSV. Defaults to the repository file under
        metadata/common/antibiotics/.
    .PARAMETER PoDirectory
        The directory holding the catalogues. Default: the repository po/ directory.
    .PARAMETER PoBaseName
        Catalogue base name. Default: antibiotics (so antibiotics.pot + antibiotics.<locale>.po).
    .PARAMETER WhatIf
        Shows the PO directory it would create, the .pot it would write, and each existing .po it would
        update, without writing any of them. The preview needs no existing -PoDirectory: where it does not
        exist, the creation is shown and the preview carries on from the directory it would be. No existing
        catalogue can live in a directory that is not there, so the summary's UpdatedLocales stays empty
        there, as it does wherever a catalogue would be new.
    .PARAMETER Confirm
        Asks before writing: -Confirm asks every time, -Confirm:$false answers for the writes. Without
        either the command does not ask, as its confirm impact is Medium.
    .OUTPUTS
        A summary object { PotPath; StringCount; UpdatedLocales }.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [string]$SubstancePath = (Join-Path $PSScriptRoot '..' '..' '..' '..' 'metadata' 'common' 'antibiotics' 'NeoIPC-Antibiotics.csv'),
        [string]$GroupPath = (Join-Path $PSScriptRoot '..' '..' '..' '..' 'metadata' 'common' 'antibiotics' 'NeoIPC-Antibiotic-Groups.csv'),
        [string]$AwareGroupPath = (Join-Path $PSScriptRoot '..' '..' '..' '..' 'metadata' 'common' 'antibiotics' 'NeoIPC-Antibiotic-AWaRe-Groups.csv'),
        [string]$ListElementsPath = (Join-Path $PSScriptRoot '..' '..' '..' '..' 'metadata' 'common' 'antibiotics' 'ListElements.csv'),
        [string]$PoDirectory = (Join-Path $PSScriptRoot '..' '..' '..' '..' 'po'),
        [string]$PoBaseName = 'antibiotics'
    )

    # A failure of this generator has to end the caller too: a caller running on past one would commit a
    # catalogue it believes was regenerated from the sources.
    $ErrorActionPreference = 'Stop'
    $strings = Get-NeoIPCAntibioticTranslationString -SubstancePath $SubstancePath -GroupPath $GroupPath -AwareGroupPath $AwareGroupPath -ListElementsPath $ListElementsPath
    if ($strings.Count -eq 0) { throw "No antibiotic translatable strings were collected from the sources." }

    if (-not (Test-Path -LiteralPath $PoDirectory)) {
        if ($PSCmdlet.ShouldProcess($PoDirectory, 'Create PO directory')) { New-Item -ItemType Directory -Path $PoDirectory -Force | Out-Null }
    }
    # Resolved to where the directory is or would be, rather than resolved through Resolve-Path: the preview
    # shows a creation it does not perform, and the .NET reads and writes below anchor a relative path at
    # the process's working directory.
    $resolvedPo = Resolve-NeoIPCFileSystemPath -Path $PoDirectory -Noun 'catalogue directory'
    # Template (.pot): every source string, msgstr empty.
    # The two catalogue files are written through the module's shared text writer, not direct .NET calls:
    # the Stop preference above turns a nested command's failure into a terminating error, but it does not
    # reach a .NET exception raised by this function's own statement — observed on PowerShell 7.7, where
    # such an exception under a caller's SilentlyContinue was recorded and execution carried on.
    $potEntries = [System.Collections.Generic.List[object]]::new()
    foreach ($s in $strings) { $potEntries.Add([ordered]@{ Msgid = $s; Msgstr = ''; Fuzzy = $false }) }
    $potPath = Join-Path $resolvedPo "$PoBaseName.pot"
    if ($PSCmdlet.ShouldProcess($potPath, 'Write antibiotic .pot')) {
        Write-NeoIPCTextFile -Path $potPath -Text (Write-NeoIPCAntibioticPoText -Entry $potEntries)
        if (-not (Test-NeoIPCMetadataPoSyntax -Path $potPath)) { Write-Warning "msgfmt reported issues in $potPath." }
    }

    # Existing per-locale catalogues: msgmerge-update only. Nothing creates new ones -- this catalogue
    # is not a Weblate component (its licence is not free, which Hosted Weblate's free plan requires),
    # so a new language is added by hand and maintained here from then on.
    $localeRe = [regex]('^' + [regex]::Escape($PoBaseName) + '\.(?<loc>[^.]+)\.po$')
    $updated = [System.Collections.Generic.List[string]]::new()
    foreach ($f in @(Get-ChildItem -LiteralPath $resolvedPo -Filter "$PoBaseName.*.po" -File -ErrorAction SilentlyContinue | Sort-Object Name)) {
        $m = $localeRe.Match($f.Name)
        if (-not $m.Success) { continue }
        $loc = $m.Groups['loc'].Value
        $existing = Read-NeoIPCAntibioticPoText -Text (Get-Content -LiteralPath $f.FullName -Raw)
        $merged = Merge-NeoIPCAntibioticPoEntry -SourceMsgid $strings -Existing $existing
        if ($PSCmdlet.ShouldProcess($f.FullName, 'Update antibiotic .po')) {
            Write-NeoIPCTextFile -Path $f.FullName -Text (Write-NeoIPCAntibioticPoText -Entry $merged -Locale $loc)
            if (-not (Test-NeoIPCMetadataPoSyntax -Path $f.FullName)) { Write-Warning "msgfmt reported issues in $($f.FullName)." }
            $updated.Add($loc)
        }
    }

    [pscustomobject]@{ PotPath = $potPath; StringCount = $strings.Count; UpdatedLocales = $updated.ToArray() }
}
