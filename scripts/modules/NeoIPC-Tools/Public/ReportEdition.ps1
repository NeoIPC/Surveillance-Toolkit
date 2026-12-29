#Requires -Version 7.6

<#
.SYNOPSIS
Read the parameters of one report preset from a presets.json file.

.DESCRIPTION
Reads the named preset's parameter set from a report's presets.json, the file the reporting
service also serves for its preset listing. The _comment key documents the file and is no
render parameter, so it is left out. Each call returns a fresh hashtable the caller may edit.
An unknown name ends the call with an error listing the names the file carries, and a file
without a presets object is refused rather than read as an empty one.

.PARAMETER PresetsFilePath
The presets.json to read, path of an existing file.

.PARAMETER Name
The preset to read, a key of the file's presets object.

.OUTPUTS
[hashtable] The preset's render parameters, camelCase keys as the document declares them.

.EXAMPLE
$preset = Get-NeoIPCReportPreset -PresetsFilePath reports/Reference-Report/presets.json -Name class-range-edition

Reads what a report of a class or range switches off, to seed the render parameters with.
#>
function Get-NeoIPCReportPreset {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string]$PresetsFilePath,

        [Parameter(Mandatory)]
        [string]$Name
    )

    if (-not (Test-Path -LiteralPath $PresetsFilePath)) {
        throw "The presets file '$PresetsFilePath' does not exist."
    }
    $document = (Get-Content -LiteralPath $PresetsFilePath -Raw) | ConvertFrom-Json
    $presets = $document.PSObject.Properties['presets']
    if ($null -eq $presets -or $null -eq $presets.Value) {
        throw "The presets file '$PresetsFilePath' carries no presets object."
    }

    $entry = $presets.Value.PSObject.Properties[$Name]
    if ($null -eq $entry) {
        $available = @($presets.Value.PSObject.Properties.Name) | Sort-Object
        throw "No preset named '$Name'. The file carries: $($available -join ', ')."
    }

    $parameters = @{}
    foreach ($property in $entry.Value.PSObject.Properties) {
        if ($property.Name -eq '_comment') {
            continue
        }
        $parameters[$property.Name] = $property.Value
    }
    return $parameters
}

<#
.SYNOPSIS
Name the preset parameters an edition-set build cannot forward.

.DESCRIPTION
An edition-set build passes its preset's parameters to the data-generation child as --key value
arguments, the way it passes explicitly named parameters, so a preset must not carry a parameter
the child would read as its own: an import bound by birth weight or gestational age (which the
set cannot cut its editions from whole), an edition parameter the child would take for another
edition specification, a file parameter the child would take for a single --file output, or a
parameter value starting with a dash: the child's parser takes no such word as a value, so it
would arrive as an option of its own. The key comparison is case-insensitive as PowerShell hashtables are; a spelling the child would not
bind at all is named too, the conservative direction. The call returns the offending parameter
names, empty when the preset can be forwarded, so the caller can refuse with its own words.

.PARAMETER PresetParameters
The parameters of one preset, as Get-NeoIPCReportPreset returns them.

.OUTPUTS
[System.String[]] The parameter names the edition-set build cannot forward, empty when the preset
can be forwarded whole.

.EXAMPLE
$conflicts = Get-NeoIPCReferenceEditionPresetConflict -PresetParameters $presetParameters

Names the parameters of one preset that an edition-set build would refuse to forward.
#>
function Get-NeoIPCReferenceEditionPresetConflict {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$PresetParameters
    )

    $reservedKeys = @(
        'BirthWeightFrom', 'BirthWeightTo', 'GestationWeeksFrom', 'GestationWeeksTo',
        'Edition', 'File'
    )
    $conflicts = [System.Collections.Generic.List[string]]::new()
    foreach ($key in $PresetParameters.Keys) {
        if ($reservedKeys -contains $key) {
            $conflicts.Add($key)
            continue
        }
        # The child's parser takes no word that starts with a dash as a value,
        # so such a value arrives as an option of its own, whatever key
        # carried it. Only string values can start so.
        if ($PresetParameters[$key] -is [string] -and $PresetParameters[$key].StartsWith('-')) {
            $conflicts.Add($key)
        }
    }
    return @($conflicts)
}

<#
.SYNOPSIS
Read the digital object identifiers given for the reports of an edition set.

.DESCRIPTION
Each report of an edition set is deposited under a digital object identifier (DOI) of its own, which
its citation prints. This reads them from entries of the form slug=doi, given as an array or, since
pwsh -File hands an array over as one string, joined by commas. Every edition of the set must be
named once, so that no report prints without its DOI unnoticed: an edition that has none is given as
'slug=', with nothing behind the sign. An unknown or repeated edition, a value that is no bare DOI,
and one DOI given to two editions end the call with an error.

.PARAMETER Value
The entries, as slug=doi.

.PARAMETER Slug
The slugs of the editions that the set holds.

.OUTPUTS
[System.Collections.Specialized.OrderedDictionary] The DOI of each edition by its slug, in the order
of -Slug, an empty string for an edition without one.

.EXAMPLE
$dois = Resolve-NeoIPCReferenceEditionDoi -Value 'overall=10.5281/zenodo.1', '500-999-g=' -Slug 'overall', '500-999-g'

Gives the overall report its DOI and states that the other one has none.
#>
function Resolve-NeoIPCReferenceEditionDoi {
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [string[]]$Value,

        [Parameter(Mandatory)]
        [string[]]$Slug
    )

    $given = @{}
    # A comma separates two entries only where a further slug= follows, since a DOI may hold one.
    $entries = @($Value | ForEach-Object { $_ -split ',(?=[^,=]+=)' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    foreach ($entry in $entries) {
        $name, $doi = $entry -split '=', 2 | ForEach-Object { $_.Trim() }
        if ($null -eq $doi) {
            throw "'$entry' is not of the form slug=doi. Name each edition with its DOI, as in 'overall=10.5281/zenodo.1234567'."
        }
        if ($Slug -cnotcontains $name) {
            throw "'$name' is no edition of the set. Its editions: $($Slug -join ', ')."
        }
        if ($given.ContainsKey($name)) {
            throw "The edition '$name' is given two DOIs."
        }
        if ($doi -and $doi -notmatch '^10\.\d{4,9}/\S*[^\s,;.]$') {
            throw "'$doi', given for the edition '$name', is no bare DOI, which starts with '10.', carries neither 'doi:' nor an address before it, and ends in no comma, semicolon, or full stop."
        }
        if ($doi -and $given.Values -contains $doi) {
            throw "The DOI '$doi' is given to two editions; each report is deposited under its own."
        }
        $given[$name] = $doi
    }
    $missing = @($Slug | Where-Object { -not $given.ContainsKey($_) })
    if ($missing) {
        throw "No DOI is given for: $($missing -join ', '). Name every edition of the set; one without a DOI is given as '$($missing[0])='."
    }

    $dois = [ordered]@{}
    foreach ($name in $Slug) { $dois[$name] = $given[$name] }
    return $dois
}

<#
.SYNOPSIS
Read the number of departments a serialized reference dataset was built from.

.DESCRIPTION
Reads the n_departments field a serialized NeoIPC reference dataset carries: the number of
distinct departments its enrolments sit in, which is the count of departments whose patient
records ended their surveillance within the dataset's period. The count is decoded in R by
jsonlite::unserializeJSON, the reader of the format jsonlite::serializeJSON writes: the
serialized shape is jsonlite's own and differs across its package versions, and only R's
reader tracks its writer. A file that is no serialized dataset, or carries no
n_departments within it, is refused with an error naming the file, since a build gate cannot
decide on a count it cannot read. Rscript must be on PATH and its R must carry jsonlite.

.PARAMETER DatasetFilePath
The dataset's JSON file, path of an existing file.

.OUTPUTS
[System.Int32]

.EXAMPLE
$departments = Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath reference.json

Reads how many departments the dataset gives its figures to.
#>
function Get-NeoIPCReferenceDatasetDepartmentCount {
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)]
        [string]$DatasetFilePath
    )

    if (-not (Test-Path -LiteralPath $DatasetFilePath)) {
        throw "The dataset file '$DatasetFilePath' does not exist."
    }
    $rscript = Get-Command -Name Rscript -ErrorAction SilentlyContinue
    if (-not $rscript) {
        throw "Reading the department count of '$(Split-Path -Leaf $DatasetFilePath)' needs Rscript on PATH."
    }
    # R's $ matches a list's names partially, so only the exact [[ read can tell
    # n_departments from a field whose name merely starts with it. Status 5 separates an
    # R without jsonlite from a file that is no dataset, and status 4 a wrong-typed
    # count from a missing one. The decoder isolates every failure of its own read in the
    # handler h and prints the message on stdout under status 6, where the refusal can
    # quote it without the startup warnings R puts on stderr; matching stderr's "Error"
    # would quote nothing in a German R, which says "Fehler". The extraction is inside
    # the isolation because serialized content of no list (a scalar) unserializes
    # successfully and fails only when indexed.
    $decoder = 'p <- commandArgs(trailingOnly = TRUE)[[1]]; h <- function(e) { cat(conditionMessage(e)); quit(save = "no", status = 6) }; if (!requireNamespace("jsonlite", quietly = TRUE)) quit(save = "no", status = 5); dataset <- tryCatch(jsonlite::unserializeJSON(readLines(p, warn = FALSE)), error = h); count <- tryCatch(dataset[["n_departments", exact = TRUE]], error = h); if (is.null(count)) quit(save = "no", status = 3); if (!(is.numeric(count) && length(count) == 1L && !is.na(count))) quit(save = "no", status = 4); cat(format(count, scientific = FALSE))'
    # The exit codes are the diagnosis, so a global native-command error preference must
    # not throw over them; the assignment is local to this function's scope.
    $nativeUseErrorActionPreference = $PSNativeCommandUseErrorActionPreference
    $PSNativeCommandUseErrorActionPreference = $false
    try {
        $reported = @(& $rscript.Source --vanilla -e $decoder $DatasetFilePath 2>&1)
        $exitCode = $LASTEXITCODE
    } finally {
        $PSNativeCommandUseErrorActionPreference = $nativeUseErrorActionPreference
    }
    # Merged stderr arrives as ErrorRecords; a warning R prints while succeeding must not
    # contaminate the count it printed on stdout.
    $printed = @($reported | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" })
    if ($exitCode -eq 5) {
        throw "Reading the department count of '$(Split-Path -Leaf $DatasetFilePath)' needs R's jsonlite package, which the R on this machine does not carry."
    }
    if ($exitCode -eq 3) {
        throw "The dataset file '$(Split-Path -Leaf $DatasetFilePath)' carries no n_departments field."
    }
    if ($exitCode -eq 4) {
        throw "The dataset file '$(Split-Path -Leaf $DatasetFilePath)' carries no single whole-number n_departments field."
    }
    if ($exitCode -eq 6) {
        # The decoder isolated its own failure and printed the message on stdout; stderr
        # may hold startup warnings before it. jsonlite reports a lexical error over
        # several lines with a caret display whose padding would read as runs of spaces
        # once joined onto the refusal line.
        $cause = ((@($printed | Where-Object { $_ }) -join ' ') -replace '\s+', ' ').Trim()
        if (-not $cause) {
            $cause = 'R isolated the failure but printed no message'
        }
        throw "The dataset file '$(Split-Path -Leaf $DatasetFilePath)' is not a serialized reference dataset (R reported: $cause)."
    }
    if ($exitCode -ne 0) {
        # R isolates its own read failures under status 6, so only a failure of the
        # Rscript call itself — R not starting, the expression never running — reaches
        # this last resort, and its stderr is all the report there is.
        $errorLines = @($reported | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" } | Where-Object { $_ })
        $cause = if ($errorLines) { $errorLines[0] } else { @($printed | Where-Object { $_ })[0] }
        throw "The dataset file '$(Split-Path -Leaf $DatasetFilePath)' is not a serialized reference dataset (R reported: $cause)."
    }
    $text = ($printed -join '').Trim()
    $count = 0L
    if ($text -notmatch '^\d+$' -or -not [long]::TryParse($text, [ref]$count) -or $count -lt [int]::MinValue -or $count -gt [int]::MaxValue) {
        throw "The dataset file '$(Split-Path -Leaf $DatasetFilePath)' gave no whole-number department count (R printed: '$text')."
    }
    return [int]$count
}

<#
.SYNOPSIS
Tell which report a serialized reference dataset belongs to.

.DESCRIPTION
Reads the birth-weight and gestational-age bounds that a serialized NeoIPC reference dataset
carries in its options and compares them with those of the published reports, whose one table,
reports/common/reference-editions.R, does the comparison. The dataset is decoded in R, as
Get-NeoIPCReferenceDatasetDepartmentCount decodes it and for the same reason, so Rscript must
be on PATH and its R must carry jsonlite.

.PARAMETER DatasetFilePath
The dataset's JSON file, path of an existing file.

.PARAMETER EditionTableFilePath
The path of reports/common/reference-editions.R.

.OUTPUTS
[System.String] The slug of a published report, 'overall' for a dataset without bounds, 'other' for
a class or range that is no published report, by its bounds or because nothing was withheld in its
calculation, or 'unwithheld' for a twin that exists for the audit of the withheld figures alone.

.EXAMPLE
$edition = Get-NeoIPCReferenceDatasetEdition -DatasetFilePath reference.json -EditionTableFilePath reports/common/reference-editions.R

Reads whether the dataset is the overall report's, and whose it is otherwise.
#>
function Get-NeoIPCReferenceDatasetEdition {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$DatasetFilePath,

        [Parameter(Mandatory)]
        [string]$EditionTableFilePath
    )

    Read-NeoIPCDatasetText -DatasetFilePath $DatasetFilePath -EditionTableFilePath $EditionTableFilePath -Expression 'reference_edition_slug_of(dataset)'
}

<#
.SYNOPSIS
Name the class or range that a Partner Report compares a department with.

.DESCRIPTION
Partner Reports of one department against several references differ in their file names by this
name. It is made from the birth-weight and gestational-age bounds in the options of the reference,
by compared_reference_name() of reports/common/reference-editions.R, whether any published report
has these bounds or not. The dataset is decoded in R, as Get-NeoIPCReferenceDatasetEdition decodes
it, so Rscript must be on PATH and its R must carry jsonlite.

.PARAMETER DatasetFilePath
The JSON file of a reference dataset, or of a department's with the reference in it.

.PARAMETER EditionTableFilePath
The path of reports/common/reference-editions.R.

.OUTPUTS
[System.String] The bounds as the published reports' slugs have them, such as '500-999-g' or
'24-27-weeks'; 'overall' for a reference without bounds; or 'none' for a department's dataset
that holds no reference.

.EXAMPLE
Get-NeoIPCComparedReferenceName -DatasetFilePath reference.json -EditionTableFilePath reports/common/reference-editions.R

Names the class or range of a reference.
#>
function Get-NeoIPCComparedReferenceName {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$DatasetFilePath,

        [Parameter(Mandatory)]
        [string]$EditionTableFilePath
    )

    Read-NeoIPCDatasetText -DatasetFilePath $DatasetFilePath -EditionTableFilePath $EditionTableFilePath -Expression 'compared_reference_name(dataset)'
}

<#
.SYNOPSIS
Tell whether a path lies in a directory, whatever links lead there.

.DESCRIPTION
Compares two paths, following every symbolic link and junction on them, so that a folder that is
reached through a link counts as what it is. A path that leads into the directory and out of it again
through a link there counts as lying in it, too, since whoever copies the directory's content takes
along what the link leads to. Neither path need exist: what does not exist yet is taken as it is
written, and so is a folder that may not be asked. A path whose links lead back to one another is
refused. The directory itself counts as lying in it. Two spellings of one root, such as a mapped drive
and its network path, count as two places; of folders that exist, Test-NeoIPCFolderWithin tells it in
any spelling.

.PARAMETER Path
The full path asked about.

.PARAMETER Directory
The full path of the directory.

.OUTPUTS
[System.Boolean] Whether the path is the directory or lies below it.

.EXAMPLE
Test-NeoIPCPathWithin -Path $twinDirPath -Directory $outputDirPath

Tells whether the first folder lies in the second, also where one of them leads through a link.
#>
function Test-NeoIPCPathWithin {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Directory
    )

    # Every place that a path passes through, each link's own place and then those of its target, and the
    # place it ends at last. $Following holds the links on whose targets it is under way.
    $placesOf = {
        param([string]$FullPath, [string[]]$Following)
        $place = [System.IO.Path]::GetPathRoot($FullPath)
        $place
        foreach ($segment in $FullPath.Substring($place.Length) -split '[\\/]' | Where-Object { $_ }) {
            $place = [System.IO.Path]::Combine($place, $segment)
            $place
            # One link at a time, for the places in between, and since Windows refuses to follow links to
            # the last target below a folder that may be entered but not listed, as on many a shared drive.
            # A folder that lets nobody ask whether it is a link counts as it is written.
            $target = try {
                if ([System.IO.Directory]::Exists($place)) { [System.IO.Directory]::ResolveLinkTarget($place, $false) }
            } catch { $null }
            if ($target) {
                if ($Following -ccontains $place) {
                    throw "The link '$place' leads back to itself, so no folder can be reached through it."
                }
                $passed = @(& $placesOf $target.FullName ($Following + $place))
                $passed
                $place = $passed[-1]
            }
        }
    }
    $directoryPlace = @(& $placesOf $Directory)[-1]
    foreach ($place in & $placesOf $Path) {
        $relative = [System.IO.Path]::GetRelativePath($directoryPlace, $place)
        if (-not [System.IO.Path]::IsPathRooted($relative) -and ($relative -split '[\\/]')[0] -ne '..') { return $true }
    }
    return $false
}

<#
.SYNOPSIS
Tell whether a folder lies in another one, however the two paths are spelled.

.DESCRIPTION
Finds a folder also where its path has another root than that of the directory, as with a mapped drive, a
network path, or the \\?\ prefix, which no comparison of the paths tells. It writes an empty file with a
name of its own into each of the two, and removes both, or warns that one stays where its folder lets
nothing be deleted. It looks for the folder's file in the directory and every folder below it, and asks for
the directory's file in the folder and every folder above it. The second way needs no folder to be listed,
and the first finds the target of a drive or a share that begins below the directory. Only where such a one
begins in a folder that may not be listed does neither find it.

Both folders have to exist. The directory itself counts as lying in it. Links below the directory are not
followed; Test-NeoIPCPathWithin follows those on a path.

.PARAMETER Path
The full path of the folder asked about, which has to take a file.

.PARAMETER Directory
The full path of the directory, which has to take a file.

.OUTPUTS
[System.Boolean] Whether the folder is the directory or lies below it.

.EXAMPLE
Test-NeoIPCFolderWithin -Path '\\server\share\reports\twins' -Directory 'R:\reports'

Tells whether the first folder lies in the second, where R: is that share.
#>
function Test-NeoIPCFolderWithin {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Directory
    )

    $probes = [System.Collections.Generic.List[string]]::new()
    try {
        $probes.Add((Write-NeoIPCProbeFile -Folder $Path))
        $name = [System.IO.Path]::GetFileName($probes[0])
        if (Get-ChildItem -LiteralPath $Directory -Filter $name -File -Recurse -Force -ErrorAction SilentlyContinue |
                Select-Object -First 1) {
            return $true
        }
        $probes.Add((Write-NeoIPCProbeFile -Folder $Directory))
        $name = [System.IO.Path]::GetFileName($probes[1])
        for ($above = $Path; $above; $above = [System.IO.Path]::GetDirectoryName($above)) {
            if ([System.IO.File]::Exists([System.IO.Path]::Combine($above, $name))) { return $true }
        }
        return $false
    } finally {
        foreach ($probe in $probes) { Clear-NeoIPCProbeFile -Path $probe }
    }
}

<#
.SYNOPSIS
Refuse a folder that would not take a build's files.

.DESCRIPTION
Writes an empty file with a name of its own into the folder and removes it, or warns that it stays where the
folder lets nothing be deleted. A build that asks before a long import does not lose its result to a folder
without the rights for it.

.PARAMETER Path
The full path of the folder, which has to exist.

.PARAMETER Renaming
Refuse also a folder that takes a file and lets it not be renamed.

.EXAMPLE
Assert-NeoIPCFolderWritable -Path $outputDirPath -Renaming

Ends in an error where the folder takes no file, or none that can be renamed there.
#>
function Assert-NeoIPCFolderWritable {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [switch]$Renaming
    )

    $probe = Write-NeoIPCProbeFile -Folder $Path
    try {
        if ($Renaming) {
            $renamed = "$probe-renamed"
            try {
                [System.IO.File]::Move($probe, $renamed)
                $probe = $renamed
            } catch {
                throw "The folder '$Path' takes a file, but lets it not be renamed: $($_.Exception.GetBaseException().Message)"
            }
        }
    } finally {
        Clear-NeoIPCProbeFile -Path $probe
    }
}
