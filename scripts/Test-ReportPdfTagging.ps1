#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
    Assert that rendered report PDFs carry the tagging structure their declarations claim.

.DESCRIPTION
    The reports declare archival PDF/A-4 alone, and a declaration a file does not honour is worse
    than no declaration: consumers trust it. This script opens the rendered PDFs and checks what
    the declarations oblige, in the file itself:

    1. every report's XMP declares pdfaid:part 4, since that identifier is where a consumer reads
       the archival claim, and none declares an accessibility standard, so no rendered file may
       carry a pdfuaid:part identifier of any value;
    2. no report is a tagged PDF: Quarto turns tagging on only for a standard that requires
       tagged structure, so a /StructTreeRoot or a /MarkInfo /Marked true under an a-4-only
       declaration means the file and its declaration disagree — a silently tagged file under an
       untagged declaration is the defect this catches;
    3. where a file nevertheless carries figure structure despite 2, the number of /Alt entries is
       at least the number of /S /Figure structure elements, so no figure stands wholly without
       accessible text. This one is a count, not a mapping: pairing each figure with its text is a
       conforming validator's job, and the count only proves no figure is missing one outright.
       Where an /Alt decodes to the image's own file name or path — the tagging engine's fallback
       whenever a figure reaches LaTeX without an alt key, which includes the bare Markdown image
       alt slot that Quarto hands to the caption instead of the graphicx alt key — the script
       reports it as a warning, which --FailOnPathAlt turns into a failure.

    A report-table row with Ua2 set turns the accessibility half around: that file must then carry
    /StructTreeRoot, /MarkInfo /Marked true, at least one /S /Sect heading structure element, and
    pdfuaid:part 2 in its XMP.

    The PDF objects live in compressed object streams, so there is nothing to read raw. The
    script reads the object graph as qpdf's own structured JSON (`qpdf --json=1
    --json-key=objects --json-object=<id>,<gen>` for every object of the file, streams excluded)
    and walks the decoded values, so a structure element written as a direct object inside its
    parent's /K is counted like any other. The XMP packet, which is an XML document, is read from
    a `qpdf --decrypt --qdf` dump of the file and parsed as XML. qpdf is required.

    Nothing in the repository's automation runs this script: it is the manual half of the gate
    pair, run by whoever produces report PDFs, who must install qpdf for it (the CI suite runs
    without it). The configuration half is
    scripts/modules/NeoIPC-Tools/Tests/ReportPdfStandards.Tests.ps1.

    PDFs are matched to reports by file name: the rendered document of the Reference Report,
    whatever the build names it inside the report's output directory, must be handed in under a
    name containing the directory's (so Reference-Report.pdf or Reference-Report.de.pdf is
    accepted for the Reference Report). Every PDF a report matches is inspected — a directory
    holding the English and a localized render checks both — and every report must have at least
    one, so a green result always means every declared report was inspected, all its renders
    among them. The run also fails when the report table and the `reports/` directories of the
    checkout holding this script disagree, so a report cannot join the tree on one side of the
    gate only.

.EXAMPLE
    pwsh scripts/Test-ReportPdfTagging.ps1 -RenderedDir tmp/renders

.PARAMETER RenderedDir
    Directory holding the rendered PDFs, named as above. Required.

.PARAMETER FailOnPathAlt
    Fail instead of warn where a figure's /Alt text decodes to its image's own file name or path.

.OUTPUTS
    Exit code 0 when every check passes, 1 otherwise. Nothing is modified.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $RenderedDir,

    [switch] $FailOnPathAlt
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not (Get-Command qpdf -ErrorAction Ignore)) {
    Write-Error 'qpdf is required to decompress the PDF object streams this script reads.' -ErrorAction Continue
    exit 1
}

# One row per report: whether it declares PDF/UA-2 next to a-4. No report declares ua-2 while
# packages its render loads stay outside the compatible column of the LaTeX Tagging Project's
# status table (https://latex3.github.io/tagging-project/tagging-status/): caption and subcaption,
# which Quarto's own pandoc filters load, and multirow, which the gt tables draw, are
# currently-incompatible, and babel is unchecked. The gate
# scripts/modules/NeoIPC-Tools/Tests/ReportPdfStandards.Tests.ps1 holds the configuration side.
$reports = @(
    @{ Name = 'Partner-Certificate'; Ua2 = $false }
    @{ Name = 'Partner-Report'; Ua2 = $false }
    @{ Name = 'Patient-Data-Report'; Ua2 = $false }
    @{ Name = 'Reference-Report'; Ua2 = $false }
    @{ Name = 'Validation-Report'; Ua2 = $false }
)

# The table must hold exactly the reports this checkout configures: a directory with a
# _quarto.yml outside the table would render ungated, and a row whose directory is gone inspects
# a PDF no build produces any more.
$configured = @(
    Get-ChildItem -LiteralPath (Join-Path (Split-Path -Parent $PSScriptRoot) 'reports') -Directory |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName '_quarto.yml') } |
        ForEach-Object Name
)
$drift = @(Compare-Object -ReferenceObject @($configured | Sort-Object) -DifferenceObject @($reports.Name | Sort-Object))
if ($drift) {
    $untabled = @($drift | Where-Object SideIndicator -eq '<=' | ForEach-Object InputObject) -join ', '
    $obsolete = @($drift | Where-Object SideIndicator -eq '=>' | ForEach-Object InputObject) -join ', '
    Write-Error "the report table and reports/ disagree: untabled [$untabled], obsolete [$obsolete]" -ErrorAction Continue
    exit 1
}

# One qpdf call serializes a thousand objects: qpdf's object selector takes 'obj,gen' behind
# each --json-object flag, so one flag rides per object and a thousand flags go in one call.
$objectBatch = 1000

function Get-PdfObjects {
    # The whole object graph of one PDF as { "id gen R" -> decoded value }, streams excluded.
    param([string] $PdfPath, [ref] $Problem)

    $oi = (& qpdf --json=1 --json-key=objectinfo $PdfPath 2>$null) -join "`n"
    if ($LASTEXITCODE -notin 0, 3) {
        $Problem.Value = "qpdf found errors reading the object list (exit $LASTEXITCODE)"
        return $null
    }
    $refs = @(($oi | ConvertFrom-Json -AsHashtable)['objectinfo'].Keys)
    if (-not $refs.Count) {
        $Problem.Value = 'qpdf listed no objects'
        return $null
    }
    $objects = @{}
    for ($i = 0; $i -lt $refs.Count; $i += $objectBatch) {
        $batch = $refs[$i..([Math]::Min($i + $objectBatch - 1, $refs.Count - 1))]
        $flags = foreach ($ref in $batch) {
            $parts = $ref -split ' '
            "--json-object=$($parts[0]),$($parts[1])"
        }
        $json = (& qpdf --json=1 --json-key=objects --json-stream-data=none @flags $PdfPath 2>$null) -join "`n"
        if ($LASTEXITCODE -notin 0, 3) {
            $Problem.Value = "qpdf found errors serializing objects (exit $LASTEXITCODE)"
            return $null
        }
        foreach ($entry in ($json | ConvertFrom-Json -AsHashtable)['objects'].GetEnumerator()) {
            $objects[$entry.Key] = $entry.Value
        }
    }
    $objects
}

function Trace-StructureNode {
    # Counts /S /Figure and /S /Sect structure elements and the /Alt entries beside them,
    # descending into direct (inline) dictionaries and arrays so an element written inside a
    # parent's /K is counted where a per-object scan would miss it.
    param($Node, [ref] $Figures, [ref] $Sects, [ref] $Alts, [ref] $PathAlts)

    if ($Node -is [System.Collections.IDictionary]) {
        $type = if ($Node.Contains('/S')) { $Node['/S'] } else { $null }
        if ($type -is [string]) {
            if ($type -eq '/Figure') { $Figures.Value++ }
            if ($type -eq '/Sect') { $Sects.Value++ }
        }
        if ($Node.Contains('/Alt') -and $Node['/Alt'] -is [string]) {
            $Alts.Value++
            # A written description ends in prose, so anything ending in an image file name is
            # the engine's path fallback — a same-directory figure's bare file name included.
            if ($Node['/Alt'] -match '(?i)\.(png|jpe?g|pdf)$') { $PathAlts.Value.Add($Node['/Alt']) }
        }
        foreach ($value in $Node.Values) { Trace-StructureNode $value -Figures $Figures -Sects $Sects -Alts $Alts -PathAlts $PathAlts }
    }
    elseif ($Node -is [System.Collections.IEnumerable] -and $Node -isnot [string]) {
        foreach ($item in $Node) { Trace-StructureNode $item -Figures $Figures -Sects $Sects -Alts $Alts -PathAlts $PathAlts }
    }
}

function Read-XmpPart {
    # A schema property of the XMP packet by its namespace URI, element form first, attribute
    # form second.
    param([xml] $Xmp, [string] $LocalName, [string] $Namespace, [string] $AttributeName)

    $elements = @($Xmp.DocumentElement.GetElementsByTagName($LocalName, $Namespace))
    if ($elements.Count) { return $elements[0].InnerText.Trim() }
    foreach ($description in $Xmp.GetElementsByTagName('Description')) {
        $value = $description.GetAttribute($LocalName, $Namespace)
        if ($value) { return $value.Trim() }
        $value = $description.GetAttribute($AttributeName)
        if ($value) { return $value.Trim() }
    }
    [string]::Empty
}

function Get-XmpStandardParts {
    # The XMP packet is an XML document; qpdf's decrypted dump carries it verbatim, and it is
    # read as the XML it is: the pdfaid and pdfuaid part properties with their schema namespaces.
    param([string] $PdfPath, [ref] $Problem)

    # qpdf exits 2 when it finds errors, a bad invocation included, and 3 on warnings alone;
    # these renders' duplicated-key warnings leave the dump complete. Only 0 and 3 continue.
    $dump = (& qpdf --decrypt --qdf --object-streams=disable $PdfPath - 2>$null) -join "`n"
    if ($LASTEXITCODE -notin 0, 3) {
        $Problem.Value = "qpdf found errors, so nothing usable was read (exit $LASTEXITCODE)"
        return $null
    }
    $begin = $dump.IndexOf('<?xpacket begin')
    $end = $dump.IndexOf('<?xpacket end')
    if ($begin -lt 0 -or $end -lt 0) { return $null }
    [xml] $xmp = $dump.Substring($begin, $dump.IndexOf('?>', $end) + 2 - $begin)
    # XMP allows a schema property as an attribute or as an element; pdfmanagement writes the
    # part properties as elements, but both forms are read.
    $pdfaid = Read-XmpPart $xmp 'part' 'http://www.aiim.org/pdfa/ns/id/' 'pdfaid:part'
    $pdfuaid = Read-XmpPart $xmp 'part' 'http://www.aiim.org/pdfua/ns/id/' 'pdfuaid:part'
    @{ Pdfaid = $pdfaid; Pdfuaid = $pdfuaid }
}

$resolved = (Resolve-Path -LiteralPath $RenderedDir).Path
$pdfs = Get-ChildItem -LiteralPath $resolved -File -Filter '*.pdf'
$failures = [System.Collections.Generic.List[string]]::new()

foreach ($report in $reports) {
    $matched = @($pdfs | Where-Object Name -Like "*$($report.Name)*.pdf")
    if (-not $matched.Count) {
        $failures.Add("$($report.Name): no rendered PDF found in $resolved")
        continue
    }

    foreach ($pdf in ($matched | Sort-Object Name)) {
        $problem = $null
        $objects = Get-PdfObjects -PdfPath $pdf.FullName -Problem ([ref] $problem)
        if (-not $objects) {
            $failures.Add("$($pdf.Name): $problem")
            continue
        }
        $xmpProblem = $null
        $xmp = Get-XmpStandardParts -PdfPath $pdf.FullName -Problem ([ref] $xmpProblem)
        if ($null -ne $xmpProblem) {
            $failures.Add("$($pdf.Name): $xmpProblem")
            continue
        }

        $failuresBeforeFile = $failures.Count

        $catalogs = @($objects.Values | Where-Object {
            $_ -is [System.Collections.IDictionary] -and $_.Contains('/Type') -and $_['/Type'] -eq '/Catalog'
        })
        $hasStruct = @($catalogs | Where-Object { $_.Contains('/StructTreeRoot') }).Count -gt 0
        # /MarkInfo may sit inline or stand behind a reference; /Marked true must hold in
        # whichever dictionary it names.
        $marked = $false
        $markInfoValue = $null
        $catalogWithMarkInfo = @($catalogs | Where-Object { $_.Contains('/MarkInfo') })
        if ($catalogWithMarkInfo.Count) {
            $markInfoValue = $catalogWithMarkInfo[0]['/MarkInfo']
            if ($markInfoValue -is [System.Collections.IDictionary]) {
                $marked = $markInfoValue.Contains('/Marked') -and $markInfoValue['/Marked'] -eq $true
            }
            elseif ($markInfoValue -is [string]) {
                $referred = $objects[$markInfoValue]
                if ($referred -is [System.Collections.IDictionary]) {
                    $marked = $referred.Contains('/Marked') -and $referred['/Marked'] -eq $true
                }
            }
        }
        $figures = 0
        $sects = 0
        $alts = 0
        $pathAlts = [System.Collections.Generic.List[string]]::new()
        foreach ($value in $objects.Values) {
            Trace-StructureNode $value -Figures ([ref] $figures) -Sects ([ref] $sects) -Alts ([ref] $alts) -PathAlts ([ref] $pathAlts)
        }

        if ($report.Ua2) {
            if (-not $hasStruct) {
                $failures.Add("$($pdf.Name): declares ua-2 but has no /StructTreeRoot")
            }
            if ($null -eq $markInfoValue) {
                $failures.Add("$($pdf.Name): declares ua-2 but has no /MarkInfo")
            }
            elseif (-not $marked) {
                $failures.Add("$($pdf.Name): declares ua-2 but its /MarkInfo does not say /Marked true")
            }
            if ($sects -lt 1) {
                $failures.Add("$($pdf.Name): declares ua-2 but carries no /S /Sect heading structure")
            }
        }
        elseif ($hasStruct) {
            $failures.Add("$($pdf.Name): declares a-4 alone but is a tagged PDF")
        }
        elseif ($marked) {
            $failures.Add("$($pdf.Name): declares a-4 alone but marks its content /Marked true")
        }

        $pdfaid = if ($xmp) { $xmp.Pdfaid } else { [string]::Empty }
        $pdfuaid = if ($xmp) { $xmp.Pdfuaid } else { [string]::Empty }
        if ($pdfaid -ne '4') {
            $failures.Add("$($pdf.Name): XMP does not declare pdfaid:part 4")
        }
        if ($report.Ua2 -and $pdfuaid -ne '2') {
            $failures.Add("$($pdf.Name): XMP does not declare pdfuaid:part 2")
        }
        if (-not $report.Ua2 -and $pdfuaid) {
            $failures.Add("$($pdf.Name): XMP declares a pdfuaid:part it does not conform to")
        }

        if ($figures -gt $alts) {
            $failures.Add("$($pdf.Name): $figures Figure elements but only $alts /Alt entries")
        }
        if ($pathAlts.Count) {
            $message = "$($pdf.Name): figure /Alt decodes to its image's file name or path ($($pathAlts -join ', '))"
            if ($FailOnPathAlt) {
                $failures.Add($message)
            } else {
                Write-Warning $message
            }
        }

        $verdict = if ($failures.Count -gt $failuresBeforeFile) { 'FAIL' } else { 'OK  ' }
        Write-Host ("{0} {1}" -f $verdict, $pdf.Name) -NoNewline
        Write-Host (" struct={0} figures={1} alts={2}" -f $hasStruct, $figures, $alts)
    }
}

if ($failures.Count) {
    foreach ($failure in $failures) {
        Write-Host "FAIL $failure"
    }
    exit 1
}
exit 0
