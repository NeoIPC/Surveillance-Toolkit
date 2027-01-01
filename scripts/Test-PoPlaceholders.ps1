#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
    Validates that placeholders in PO file translations haven't been replaced with constant values.

.DESCRIPTION
    This script validates PO (Portable Object) translation files to ensure that placeholders,
    variables, and references in the source strings (msgid) are preserved in translations (msgstr).
    
    It checks for:
    - Printf-style placeholders (%s, %d, %f, etc.)
    - R code expressions (`r variable`)
    - Quarto cross-references (@fig-*, @tbl-*, etc.)
    - .NET placeholders ({0}, {1}, etc.)
    - Named placeholders ({hospital}, {column}, etc.), compared as sets since a translation may
      reorder them
    - LaTeX text markers (\text{...})

    A fuzzy entry is counted but not checked: po4a renders only translated entries, and a draft that
    still carries an old placeholder is Weblate's to flag while it waits for review.

    Active entries whose msgid the family template no longer carries — the catalogue lagging the
    English source — never affect the exit code, -ReportOnly or not: they say a catalogue
    regeneration is owed, not that a translation is wrong. A catalogue family listed in
    po/weblate-owned.txt is Weblate's, awaiting the next drain pull request, and gets one line
    counting its entries and languages ("documentation: 3 stale active entries in 2 languages
    await the Weblate drain"), its entries behind -Verbose alone; the summary counts these apart
    from the repository-owned warnings in a line of their own. The other families are reported
    as warnings naming catalogue and msgid line, under a per-catalogue line ("antibiotics, de:
    1,204 stale active entries") listing at most ten of them with the rest behind -Verbose. The
    comparison keys the msgid together with its msgctxt where one is present; see Get-PoEntries
    for what the parser reads.

    The script reports violations with file paths, line numbers, and context. It returns the
    count of violations as the exit code (capped at 255).

.PARAMETER Path
    Path to PO files or directory containing PO files. Supports wildcards.
    Default: po\*.po

.PARAMETER Include
    Array of specific file paths to include in validation.

.PARAMETER Category
    Filter PO files by category based on filename pattern.
    Valid values: reports, documentation, glossary, infectious_agents, antibiotics, metadata, all
    Default: all

    The PowerShell message catalogue has no category here because it does not follow the
    <category>.<lang>.po naming the filter matches — its files are scripts/po/<lang>.po, named by
    language alone. Validate it with `-Path scripts/po` instead, leaving Category at 'all'.

.PARAMETER Quiet
    Suppress summary output. Only violations are displayed.

.PARAMETER OutputFile
    Path to write validation results. Output is formatted text with all violations and summary.

.PARAMETER ReportOnly
    Report the violations without failing on them: the exit code becomes 0 however many are found.
    A run that could not inspect anything still exits non-zero, so this waives the verdict on the
    translations without also waiving the check that this script ran at all.

.PARAMETER WeblateOwnedFile
    A text file naming one Weblate-owned catalogue family per line, by the first part of its file
    name (reports, documentation, and so on); blank lines and lines starting with # are ignored.
    Defaults to po/weblate-owned.txt, which the catalogue-ownership gate of the build workflow
    reads too, so the two cannot name different owners. The list is read whatever -ReportOnly says:
    a file that is missing, holds no name, or holds a line that is not small letters, digits and _
    alone ends the run with exit code 1, since a run that could not read the owners vouches for
    nothing.

.EXAMPLE
    .\Test-PoPlaceholders.ps1
    Validates all PO files in the po\ directory.

.EXAMPLE
    .\Test-PoPlaceholders.ps1 -Category reports -Verbose
    Validates only report PO files with detailed output for passing validations.

.EXAMPLE
    .\Test-PoPlaceholders.ps1 -Path "po\reports.*.po" -OutputFile "validation-report.txt"
    Validates report PO files and writes results to a file.

.EXAMPLE
    .\Test-PoPlaceholders.ps1 -Include "po\reports.de.po","po\reports.es.po"
    Validates specific PO files.

.NOTES
    Author: NeoIPC Surveillance Toolkit
    Date: January 26, 2026
    Exit Code: Number of violations found (capped at 255), or 0 under -ReportOnly. A run that matched
    no files exits 1 either way — "inspected nothing" is not a pass, and neither is a run that could
    not read its ownership list; see -WeblateOwnedFile.
#>

[CmdletBinding()]
param(
    [Parameter()]
    # Resolved from the script's own location, not $PWD, so the default works from any working
    # directory. The previous default ("po\*.po") was relative to the current directory, so it matched
    # nothing whenever the script ran from anywhere but the repository root — which, combined with the
    # no-match exit below, made this silently validate zero files. The backslash was not the cause:
    # PowerShell accepts it as a separator on Linux too.
    [string]$Path = (Join-Path (Split-Path -Parent $PSScriptRoot) 'po'),
    
    [Parameter()]
    [string[]]$Include,
    
    [Parameter()]
    [ValidateSet('reports', 'documentation', 'glossary', 'infectious_agents', 'antibiotics', 'metadata', 'all')]
    [string]$Category = 'all',
    
    [Parameter()]
    [switch]$Quiet,
    
    [Parameter()]
    [string]$OutputFile,

    [Parameter()]
    [switch]$ReportOnly,

    [Parameter()]
    [string]$WeblateOwnedFile = (Join-Path (Split-Path -Parent $PSScriptRoot) 'po/weblate-owned.txt')
)

# The catalogue families Weblate owns, one name per line, from the one file the catalogue-ownership
# job of the build workflow also reads — the gate and this report cannot name different owners
# then. The list is read before any catalogue is opened, because the stale-entry display below
# classifies by it: a run that could not read who owns what shows counts it cannot attribute, so it
# vouches for nothing and says so, -ReportOnly included, which waives the verdict on the
# translations alone. Both readers refuse the same three states — the file missing, a list without
# any name, and a line that is no name.
if (-not (Test-Path -LiteralPath $WeblateOwnedFile -PathType Leaf)) {
    Write-Host "$WeblateOwnedFile is missing — without the list of Weblate-owned catalogues, this run vouches for nothing." -ForegroundColor Red
    exit 1
}
$weblateOwned = [System.Collections.Generic.HashSet[string]]::new()
foreach ($ownedLine in @(Get-Content -LiteralPath $WeblateOwnedFile)) {
    # A blank or a comment line carries no name; every other line must be one name alone, so the
    # two readers of this file cannot read different lists from it. The comparison is -cnotmatch
    # because the workflow gate's grep is case-sensitive: case-folded here, a capitalised line
    # would pass this reader, own nothing in the case-sensitive set, and be refused there.
    if ($ownedLine -eq '' -or $ownedLine.StartsWith('#')) {
        continue
    }
    if ($ownedLine -cnotmatch '^[a-z0-9_]+$') {
        Write-Host "$WeblateOwnedFile holds a line that is no name (small letters, digits and _ only): $ownedLine — this run vouches for nothing." -ForegroundColor Red
        exit 1
    }
    $null = $weblateOwned.Add($ownedLine)
}
if ($weblateOwned.Count -eq 0) {
    Write-Host "$WeblateOwnedFile lists no catalogue — this run vouches for nothing." -ForegroundColor Red
    exit 1
}

#region Helper Functions

function Get-PoEntries {
    <#
    .SYNOPSIS
        Parses a PO file and extracts msgid/msgstr pairs with metadata.

    .DESCRIPTION
        Every entry it reads is returned, untranslated ones with an empty MsgStr. Obsolete (#~)
        entries never appear: the expression reads only
        uncommented entries. msgid_plural entries never appear either, as msgstr must follow msgid
        directly; the repository's catalogues carry no msgid_plural. A msgctxt is read only in its
        one-line form: the msgid is keyed with the msgctxt line directly above it, so one wrapped
        across lines leaves the entry with an empty context. Against its own template pair that empty
        context reads as a false stale. It reads as fresh only where the template also carries a
        context-free entry of the same msgid, whose key the empty context then matches and so masks
        the genuinely stale one. No committed catalogue or template wraps one across lines.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$FilePath
    )
    
    $content = Get-Content -Path $FilePath -Raw -Encoding UTF8
    # Normalize line endings to Unix style for consistent parsing
    $content = $content -replace "`r`n", "`n"
    $physicalLines = $content -split "`n"
    $entries = [System.Collections.Generic.List[object]]::new()
    # Line numbers come from counting newlines from the last entry counted to this one. Re-splitting all
    # the text before every match is quadratic in the file's size and turns a large catalogue into a
    # minutes-long run. $countedTo is the character already accounted for and $lineAtCounted the 1-based
    # line that character begins; both advance to each kept entry below.
    $countedTo = 0
    $lineAtCounted = 1
    
    # Regex to match PO entries with comments, msgid, and msgstr
    $pattern = '(?ms)^(#.*?\n)?(msgid\s+"(?:[^"\\]|\\.)*"(?:\n"(?:[^"\\]|\\.)*")*)\s+(msgstr\s+"(?:[^"\\]|\\.)*"(?:\n"(?:[^"\\]|\\.)*")*)'
    
    # Not $matches: that is PowerShell's automatic variable, and this function also relies on the real
    # one further down, where `$comments -match ...` populates it and the capture group is read back.
    # Binding the collection to that same name put both in one scope, and it survived only because
    # foreach evaluates its collection once before -match overwrites it.
    $entryMatches = [regex]::Matches($content, $pattern)

    foreach ($match in $entryMatches) {
        $comments = $match.Groups[1].Value
        $msgidBlock = $match.Groups[2].Value
        $msgstrBlock = $match.Groups[3].Value
        
        # Extract the actual strings (handle multiline)
        $msgid = Get-PoString -Block $msgidBlock
        $msgstr = Get-PoString -Block $msgstrBlock
        
        # Line numbers. The interval from $countedTo to this match spans every earlier match, because
        # the counters advance only here; the line of each entry is therefore right whatever stands
        # between two entries.
        $between = $content.Substring($countedTo, $match.Index - $countedTo)
        $lineAtCounted += $between.Length - $between.Replace("`n", '').Length
        $countedTo = $match.Index
        $entryStartLine = $lineAtCounted

        # The msgid's own line, which a caller pointing at the entry needs: an entry may begin with
        # comment lines, and an obsolete entry consists of nothing but comment lines ('#~'), which
        # the expression above folds into the next live entry's comment block — so the entry start
        # is not always the msgid's line.
        $msgidLine = $entryStartLine + ($comments -split "`n").Count - 1

        # A msgctxt line sits directly above the msgid and the expression does not capture it; the
        # stale-entry check needs it to tell two keys' equal English text apart.
        $msgCtxt = ''
        if ($msgidLine -ge 2) {
            $lineAbove = $physicalLines[$msgidLine - 2]
            if ($lineAbove -match '^msgctxt ("(?:[^"\\]|\\.)*")\s*$') {
                $msgCtxt = $matches[1]
            }
        }
        
        # Calculate where msgstr starts within the match
        $textBeforeMsgstr = $match.Groups[1].Value + $match.Groups[2].Value
        # Count the number of lines (not newlines) in the text before msgstr
        $linesBeforeMsgstr = ($textBeforeMsgstr.TrimEnd("`n") -split "`n").Count
        $msgstrLine = $entryStartLine + $linesBeforeMsgstr
        
        # Find the column where msgstr content starts (after 'msgstr "')
        $msgstrFirstLine = ($msgstrBlock -split "`n")[0]
        # +2 because: IndexOf gives 0-based position of quote, +1 for 1-based, +1 to skip quote
        $msgstrColumn = $msgstrFirstLine.IndexOf('"') + 2
        if ($msgstrColumn -eq 1) { $msgstrColumn = 1 }
        
        # Check for fuzzy flag
        $isFuzzy = $comments -match '#,\s*fuzzy'
        
        # Extract source reference
        $sourceRef = ''
        if ($comments -match '#:\s*(.+)') {
            $sourceRef = $matches[1].Trim()
        }
        
        $entries.Add([PSCustomObject]@{
            LineNumber = $msgstrLine
            MsgIdLine = $msgidLine
            MsgCtxt = $msgCtxt
            Column = $msgstrColumn
            SourceRef = $sourceRef
            IsFuzzy = $isFuzzy
            MsgId = $msgid
            MsgStr = $msgstr
            MsgStrBlock = $msgstrBlock
            Comments = $comments
        })
    }
    
    return $entries
}

function Get-PoString {
    <#
    .SYNOPSIS
        Extracts the actual string value from a msgid or msgstr block.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Block
    )
    
    # Remove msgid/msgstr prefix and extract quoted strings
    $strings = [regex]::Matches($Block, '"((?:[^"\\]|\\.)*)"')
    
    $result = ($strings | ForEach-Object { $_.Groups[1].Value }) -join ''
    
    # Unescape in one pass, each escape read from its own backslash: replacing one sequence after
    # another reads the \t of an escaped \\text as a tab.
    $result = $result -replace '\\(.)', {
        switch -CaseSensitive ($_.Groups[1].Value) {
            'n' { "`n" }
            't' { "`t" }
            'r' { "`r" }
            default { $_ }
        }
    }

    return $result
}

function Get-PoFilePosition {
    <#
    .SYNOPSIS
        Maps an offset in the concatenated/unescaped string to the actual file line and column.
    #>
    param(
        [Parameter(Mandatory)]
        [PSCustomObject]$Entry,
        
        [Parameter(Mandatory)]
        [int]$StringOffset
    )
    
    # For single-line msgstr, it's simple
    $msgstrLines = $Entry.MsgStrBlock -split "`n"
    if ($msgstrLines.Count -eq 1) {
        return @{
            Line = $Entry.LineNumber
            Column = $Entry.Column + $StringOffset
        }
    }
    
    # For multiline msgstr, we need to map through the concatenated content
    # Extract the raw quoted strings (before unescaping)
    $quotedStrings = [regex]::Matches($Entry.MsgStrBlock, '"((?:[^"\\]|\\.)*)"')
    
    $currentOffset = 0
    $currentLine = 0
    
    foreach ($match in $quotedStrings) {
        $rawString = $match.Groups[1].Value
        
        # Unescape to match the concatenated string
        $unescapedString = $rawString
        $unescapedString = $unescapedString -replace '\\n', "`n"
        $unescapedString = $unescapedString -replace '\\t', "`t"
        $unescapedString = $unescapedString -replace '\\"', '"'
        $unescapedString = $unescapedString -replace '\\\\', '\'
        
        $stringLength = $unescapedString.Length
        
        if ($StringOffset -lt ($currentOffset + $stringLength)) {
            # The offset is within this quoted string segment
            $offsetInSegment = $StringOffset - $currentOffset
            
            # Now map through the raw string to account for escape sequences
            $rawOffset = 0
            $unescapedOffset = 0
            
            while ($unescapedOffset -lt $offsetInSegment -and $rawOffset -lt $rawString.Length) {
                if ($rawString[$rawOffset] -eq '\' -and $rawOffset + 1 -lt $rawString.Length) {
                    $escapeChar = $rawString[$rawOffset + 1]
                    if ($escapeChar -eq 'n' -or $escapeChar -eq 't' -or $escapeChar -eq '"' -or $escapeChar -eq '\') {
                        $rawOffset += 2
                        $unescapedOffset += 1
                    } else {
                        $rawOffset += 1
                        $unescapedOffset += 1
                    }
                } else {
                    $rawOffset += 1
                    $unescapedOffset += 1
                }
            }
            
            # Calculate the column position
            $lineContent = $msgstrLines[$currentLine]
            $quotePos = $lineContent.IndexOf('"')
            
            return @{
                Line = $Entry.LineNumber + $currentLine
                Column = $quotePos + 1 + $rawOffset
            }
        }
        
        $currentOffset += $stringLength
        $currentLine++
    }
    
    # Fallback to the last line if offset is beyond content
    return @{
        Line = $Entry.LineNumber + $msgstrLines.Count - 1
        Column = $Entry.Column
    }
}

function Get-PrintfPlaceholders {
    <#
    .SYNOPSIS
        Extracts all printf-style placeholders from a string.
    #>
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )
    
    # The space flag is left out: with it, the per cent sign of "70% of" would be a placeholder. A
    # conversion a letter follows is no placeholder but the tail of a word — German "100%ige", Dutch
    # "%-grootte" and "%-intervallen" — and the lookahead below is what separates those from real
    # ones. Nor does a conversion begin directly after a number, or after the placeholder that stands
    # for one, where the sign is a per cent sign: Estonian writes "50%-s" and "80%-d", with the ending
    # of the case. A template that holds a conversion written directly against a letter or a number
    # would be misread, and the suite's test over the repository's own templates refuses such a template.
    $pattern = '(?<![0-9}])%[-+0#]*[0-9]*\.?[0-9]*[sdifuxoegcp](?![A-Za-z])'
    # Not $matches - that name belongs to PowerShell's automatic variable.
    $tokenMatches = [regex]::Matches($Text, $pattern)

    return @($tokenMatches | ForEach-Object { $_.Value })
}

function Get-RCodeExpressions {
    <#
    .SYNOPSIS
        Extracts all R code expressions from a string.
    #>
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )
    
    # Match R code: `r ...`
    $pattern = '`r\s+[^`]+'
    # Not $matches - that name belongs to PowerShell's automatic variable.
    $tokenMatches = [regex]::Matches($Text, $pattern)

    return @($tokenMatches | ForEach-Object { $_.Value })
}

function Get-QuartoCrossRefs {
    <#
    .SYNOPSIS
        Extracts all Quarto cross-references from a string.
    #>
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )
    
    # Match Quarto cross-references: @fig-*, @tbl-*, etc.
    $pattern = '@(fig|tbl|eq|sec|lst|thm|lem|cor|prp|cnj|def|exm|exr)-[a-zA-Z0-9_-]+'
    # Not $matches - that name belongs to PowerShell's automatic variable.
    $tokenMatches = [regex]::Matches($Text, $pattern)

    return @($tokenMatches | ForEach-Object { $_.Value })
}

function Get-DotNetPlaceholders {
    <#
    .SYNOPSIS
        Extracts all .NET-style placeholders from a string.
    #>
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )
    
    # Match .NET placeholders: {0}, {1}, {0:format}, etc.
    $pattern = '\{[0-9]+(?::[^}]*)?\}'
    # Not $matches - that name belongs to PowerShell's automatic variable.
    $tokenMatches = [regex]::Matches($Text, $pattern)

    return @($tokenMatches | ForEach-Object { $_.Value })
}

function Get-NamedPlaceholders {
    <#
    .SYNOPSIS
        Extracts the distinct named placeholders ({name}) from a string, sorted.
    .DESCRIPTION
        A name starts with a letter or an underscore, so neither a Quarto heading anchor ({#sec-...})
        nor a .NET index ({0}) is taken for one. Two brace groups are not placeholders either: glue
        reads a doubled brace as a literal one, so {{name}} is text, and a group straight after a TeX
        command, as in \text{days}, is that command's argument.
    #>
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $unescaped = $Text -replace '\{\{|\}\}', ''
    $pattern = '(?<!\\[A-Za-z]+)\{[A-Za-z_][A-Za-z0-9_]*\}'
    # Not $matches - that name belongs to PowerShell's automatic variable.
    $tokenMatches = [regex]::Matches($unescaped, $pattern)

    # Case-sensitive, as glue's names are.
    return @($tokenMatches | ForEach-Object { $_.Value } | Sort-Object -Unique -CaseSensitive)
}

function Get-LaTeXTextMarkers {
    <#
    .SYNOPSIS
        Extracts all LaTeX text markers from a string.
    #>
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )
    
    # Match LaTeX text markers: \text{...}
    $pattern = '\\text\{[^}]*\}'
    # Not $matches - that name belongs to PowerShell's automatic variable.
    $tokenMatches = [regex]::Matches($Text, $pattern)

    return @($tokenMatches | ForEach-Object { $_.Value })
}

function Test-PlaceholderMatch {
    <#
    .SYNOPSIS
        Validates that msgstr contains the same placeholders as msgid.
    #>
    param(
        [Parameter(Mandatory)]
        [PSCustomObject]$Entry,
        
        [Parameter(Mandatory)]
        [string]$FilePath,
        
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.ArrayList]$Violations
    )
    
    $hasViolation = $false
    
    # Test printf placeholders
    $msgidPrintf = Get-PrintfPlaceholders -Text $Entry.MsgId
    $msgstrPrintf = Get-PrintfPlaceholders -Text $Entry.MsgStr
    
    if ($msgidPrintf.Count -ne $msgstrPrintf.Count) {
        $hasViolation = $true
        
        # Find the position of the error in the file
        $stringOffset = 0
        if ($msgstrPrintf.Count -gt 0) {
            # Point to the first placeholder in msgstr
            $stringOffset = $Entry.MsgStr.IndexOf($msgstrPrintf[0])
        } elseif ($msgidPrintf.Count -gt 0) {
            # No placeholders found - try to find likely replacement
            if ($Entry.MsgStr -match '(\d+\s*%|\d+-)') {
                $stringOffset = $Entry.MsgStr.IndexOf($matches[1])
            }
        }
        
        if ($stringOffset -lt 0) { $stringOffset = 0 }
        $position = Get-PoFilePosition -Entry $Entry -StringOffset $stringOffset
        
        Add-Violation -Violations $Violations -FilePath $FilePath -Entry $Entry `
            -Type "Printf placeholders" `
            -Expected $msgidPrintf.Count `
            -Found $msgstrPrintf.Count `
            -ExpectedItems ($msgidPrintf -join ', ') `
            -FoundItems ($msgstrPrintf -join ', ') `
            -ErrorLine $position.Line `
            -ErrorColumn $position.Column
    }
    elseif ($msgidPrintf.Count -gt 0) {
        Write-Verbose "  [OK] Printf placeholders match ($($msgidPrintf.Count))"
    }
    
    # Test R code expressions
    $msgidRCode = Get-RCodeExpressions -Text $Entry.MsgId
    $msgstrRCode = Get-RCodeExpressions -Text $Entry.MsgStr
    
    if ($msgidRCode.Count -ne $msgstrRCode.Count) {
        $hasViolation = $true
        
        # Find the position of the error
        $stringOffset = 0
        if ($msgstrRCode.Count -gt 0) {
            $stringOffset = $Entry.MsgStr.IndexOf($msgstrRCode[0])
        } elseif ($msgidRCode.Count -gt 0 -and $Entry.MsgStr -match '\d+') {
            $stringOffset = $Entry.MsgStr.IndexOf($matches[0])
        }
        
        if ($stringOffset -lt 0) { $stringOffset = 0 }
        $position = Get-PoFilePosition -Entry $Entry -StringOffset $stringOffset
        
        Add-Violation -Violations $Violations -FilePath $FilePath -Entry $Entry `
            -Type "R code expressions" `
            -Expected $msgidRCode.Count `
            -Found $msgstrRCode.Count `
            -ExpectedItems ($msgidRCode -join ', ') `
            -FoundItems ($msgstrRCode -join ', ') `
            -ErrorLine $position.Line `
            -ErrorColumn $position.Column
    }
    elseif ($msgidRCode.Count -gt 0) {
        # The same spans, as often each and in any order, since a sentence may need another one. They are
        # compared by their characters, letter case included, as R reads them.
        $expectedSpans = [string[]]@($msgidRCode)
        $foundSpans = [string[]]@($msgstrRCode)
        [array]::Sort($expectedSpans, [System.StringComparer]::Ordinal)
        [array]::Sort($foundSpans, [System.StringComparer]::Ordinal)

        if (-not [System.Linq.Enumerable]::SequenceEqual($expectedSpans, $foundSpans, [System.StringComparer]::Ordinal)) {
            $hasViolation = $true
            Add-Violation -Violations $Violations -FilePath $FilePath -Entry $Entry `
                -Type "R code expressions (content mismatch)" `
                -Expected $msgidRCode.Count `
                -Found $msgstrRCode.Count `
                -ExpectedItems ($msgidRCode -join ', ') `
                -FoundItems ($msgstrRCode -join ', ')
        }
        else {
            Write-Verbose "  [OK] R code expressions match and preserved ($($msgidRCode.Count))"
        }
    }
    
    # Test Quarto cross-references
    $msgidCrossRefs = Get-QuartoCrossRefs -Text $Entry.MsgId
    $msgstrCrossRefs = Get-QuartoCrossRefs -Text $Entry.MsgStr
    
    if ($msgidCrossRefs.Count -ne $msgstrCrossRefs.Count) {
        $hasViolation = $true
        
        # Find the position of the error
        $stringOffset = 0
        if ($msgstrCrossRefs.Count -gt 0) {
            $stringOffset = $Entry.MsgStr.IndexOf($msgstrCrossRefs[0])
        }
        
        if ($stringOffset -lt 0) { $stringOffset = 0 }
        $position = Get-PoFilePosition -Entry $Entry -StringOffset $stringOffset
        
        Add-Violation -Violations $Violations -FilePath $FilePath -Entry $Entry `
            -Type "Quarto cross-references" `
            -Expected $msgidCrossRefs.Count `
            -Found $msgstrCrossRefs.Count `
            -ExpectedItems ($msgidCrossRefs -join ', ') `
            -FoundItems ($msgstrCrossRefs -join ', ') `
            -ErrorLine $position.Line `
            -ErrorColumn $position.Column
    }
    elseif ($msgidCrossRefs.Count -gt 0) {
        Write-Verbose "  [OK] Quarto cross-references match ($($msgidCrossRefs.Count))"
    }
    
    # Test .NET placeholders
    $msgidDotNet = Get-DotNetPlaceholders -Text $Entry.MsgId
    $msgstrDotNet = Get-DotNetPlaceholders -Text $Entry.MsgStr
    
    if ($msgidDotNet.Count -ne $msgstrDotNet.Count) {
        $hasViolation = $true
        
        # Find the position of the error
        $stringOffset = 0
        if ($msgstrDotNet.Count -gt 0) {
            $stringOffset = $Entry.MsgStr.IndexOf($msgstrDotNet[0])
        }
        
        if ($stringOffset -lt 0) { $stringOffset = 0 }
        $position = Get-PoFilePosition -Entry $Entry -StringOffset $stringOffset
        
        Add-Violation -Violations $Violations -FilePath $FilePath -Entry $Entry `
            -Type ".NET placeholders" `
            -Expected $msgidDotNet.Count `
            -Found $msgstrDotNet.Count `
            -ExpectedItems ($msgidDotNet -join ', ') `
            -FoundItems ($msgstrDotNet -join ', ') `
            -ErrorLine $position.Line `
            -ErrorColumn $position.Column
    }
    elseif ($msgidDotNet.Count -gt 0) {
        Write-Verbose "  [OK] .NET placeholders match ($($msgidDotNet.Count))"
    }

    # Test named placeholders. Compared as sets rather than counts or sequences: a translation may
    # place them in another order, but must keep every name and add none. A dropped name loses its
    # value from the sentence without an error, and a renamed one aborts the render.
    $msgidNamed = Get-NamedPlaceholders -Text $Entry.MsgId
    $msgstrNamed = Get-NamedPlaceholders -Text $Entry.MsgStr

    if (($msgidNamed -join ',') -cne ($msgstrNamed -join ',')) {
        $hasViolation = $true

        # Point at the first name the translation carries that the source does not, if any.
        $stringOffset = 0
        $stray = @($msgstrNamed | Where-Object { $_ -cnotin $msgidNamed })
        if ($stray.Count -gt 0) {
            $stringOffset = $Entry.MsgStr.IndexOf($stray[0])
        }

        if ($stringOffset -lt 0) { $stringOffset = 0 }
        $position = Get-PoFilePosition -Entry $Entry -StringOffset $stringOffset

        Add-Violation -Violations $Violations -FilePath $FilePath -Entry $Entry `
            -Type "Named placeholders" `
            -Expected $msgidNamed.Count `
            -Found $msgstrNamed.Count `
            -ExpectedItems ($msgidNamed -join ', ') `
            -FoundItems ($msgstrNamed -join ', ') `
            -ErrorLine $position.Line `
            -ErrorColumn $position.Column
    }
    elseif ($msgidNamed.Count -gt 0) {
        Write-Verbose "  [OK] Named placeholders match ($($msgidNamed.Count))"
    }
    
    # Test LaTeX text markers
    $msgidLaTeX = Get-LaTeXTextMarkers -Text $Entry.MsgId
    $msgstrLaTeX = Get-LaTeXTextMarkers -Text $Entry.MsgStr
    
    if ($msgidLaTeX.Count -ne $msgstrLaTeX.Count) {
        $hasViolation = $true
        
        # Find the position of the error
        $stringOffset = 0
        if ($msgstrLaTeX.Count -gt 0) {
            $stringOffset = $Entry.MsgStr.IndexOf($msgstrLaTeX[0])
        }
        
        if ($stringOffset -lt 0) { $stringOffset = 0 }
        $position = Get-PoFilePosition -Entry $Entry -StringOffset $stringOffset
        
        Add-Violation -Violations $Violations -FilePath $FilePath -Entry $Entry `
            -Type "LaTeX text markers" `
            -Expected $msgidLaTeX.Count `
            -Found $msgstrLaTeX.Count `
            -ExpectedItems ($msgidLaTeX -join ', ') `
            -FoundItems ($msgstrLaTeX -join ', ') `
            -ErrorLine $position.Line `
            -ErrorColumn $position.Column
    }
    elseif ($msgidLaTeX.Count -gt 0) {
        Write-Verbose "  [OK] LaTeX text markers match ($($msgidLaTeX.Count))"
    }
    
    return $hasViolation
}

function Add-Violation {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.ArrayList]$Violations,
        
        [Parameter(Mandatory)]
        [string]$FilePath,
        
        [Parameter(Mandatory)]
        [PSCustomObject]$Entry,
        
        [Parameter(Mandatory)]
        [string]$Type,
        
        [Parameter(Mandatory)]
        [int]$Expected,
        
        [Parameter(Mandatory)]
        [int]$Found,
        
        [Parameter()]
        [string]$ExpectedItems = '',
        
        [Parameter()]
        [string]$FoundItems = '',
        
        [Parameter()]
        [int]$ErrorLine = -1,
        
        [Parameter()]
        [int]$ErrorColumn = -1
    )
    
    # Use provided error position or default to entry position
    $line = if ($ErrorLine -gt 0) { $ErrorLine } else { $Entry.LineNumber }
    $column = if ($ErrorColumn -gt 0) { $ErrorColumn } else { $Entry.Column }
    
    $violation = [PSCustomObject]@{
        File = $FilePath
        Line = $line
        Column = $column
        Type = $Type
        Expected = $Expected
        Found = $Found
        ExpectedItems = $ExpectedItems
        FoundItems = $FoundItems
        MsgId = $Entry.MsgId
        MsgStr = $Entry.MsgStr
        SourceRef = $Entry.SourceRef
    }
    
    $null = $Violations.Add($violation)
}

function Format-Violation {
    param(
        [Parameter(Mandatory)]
        [PSCustomObject]$Violation
    )
    
    $msgIdPreview = Get-StringPreview -Text $Violation.MsgId -MaxLength 100
    $msgStrPreview = Get-StringPreview -Text $Violation.MsgStr -MaxLength 100
    
    # Use VS Code-friendly format: file:line:column: severity: message
    # This makes the file path clickable in VS Code's terminal
    $output = "$($Violation.File):$($Violation.Line):$($Violation.Column): error: $($Violation.Type): expected $($Violation.Expected), found $($Violation.Found)`n"
    
    if ($Violation.ExpectedItems) {
        $output += "  Expected: $($Violation.ExpectedItems)`n"
    }
    if ($Violation.FoundItems) {
        $output += "  Found: $($Violation.FoundItems)`n"
    }
    
    $output += "  msgid:  $msgIdPreview`n"
    $output += "  msgstr: $msgStrPreview"
    
    if ($Violation.SourceRef) {
        $output += "`n  source: $($Violation.SourceRef)"
    }
    
    return $output
}

function Get-StringPreview {
    param(
        [Parameter(Mandatory)]
        [string]$Text,
        
        [Parameter()]
        [int]$MaxLength = 100
    )
    
    $preview = $Text -replace '\r?\n', '↵'
    
    if ($preview.Length -gt $MaxLength) {
        $preview = $preview.Substring(0, $MaxLength) + '...'
    }
    
    return $preview
}

function Format-EntryCount {
    param(
        [Parameter(Mandatory)]
        [int]$Count
    )
    
    # Invariant culture, not the machine's: these counts appear on consoles and CI logs around the
    # world, and a thousands separator that follows the locale makes the same run print two different
    # reports.
    [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, '{0:#,0}', $Count)
}

#endregion

#region Main Logic

# Resolve file paths
$filesToValidate = @()

if ($Include) {
    $filesToValidate = $Include | ForEach-Object {
        if (Test-Path $_) {
            Get-Item $_ | Select-Object -ExpandProperty FullName
        }
    }
}
else {
    if (Test-Path $Path -PathType Container) {
        # -Filter "*.po" also matches *.pot on Windows (legacy short-name matching), so check the
        # extension explicitly — the .pot templates are not translations and have nothing to compare.
        $filesToValidate = Get-ChildItem -Path $Path -Filter "*.po" -File |
            Where-Object { $_.Extension -eq '.po' } |
            Select-Object -ExpandProperty FullName
    }
    elseif (Test-Path $Path) {
        $filesToValidate = @((Get-Item $Path).FullName)
    }
    else {
        $filesToValidate = Get-ChildItem -Path $Path -File | Select-Object -ExpandProperty FullName
    }
}

# Filter by category
if ($Category -ne 'all') {
    $filesToValidate = $filesToValidate | Where-Object {
        $fileName = Split-Path -Leaf $_
        $fileName -match "^$Category\."
    }
}

if ($filesToValidate.Count -eq 0) {
    # Fail rather than pass. As a CI gate, "validated nothing" reported as success is the worst
    # outcome available: it looks green while checking no files at all.
    Write-Error "No PO files found matching the specified criteria (Path: '$Path', Category: '$Category')."
    exit 1
}

Write-Host "Validating $($filesToValidate.Count) PO file(s)..." -ForegroundColor Cyan
Write-Host

$allViolations = New-Object System.Collections.ArrayList
$totalEntries = 0
$fuzzyEntries = 0
$fileStats = @{}
# A catalogue this script could not parse. Kept apart from the violations because it is a statement
# about the run rather than about a translation, and so must fail even under -ReportOnly.
$unparseable = [System.Collections.Generic.List[string]]::new()
# Each catalogue's parsed entries, untranslated included, kept for the stale-entry check below so no
# catalogue is parsed twice — these files run to tens of thousands of lines.
$parsedByFile = @{}

foreach ($file in $filesToValidate) {
    $fileName = Split-Path -Leaf $file
    Write-Verbose "Processing $fileName..."

    $entries = @(Get-PoEntries -FilePath $file)
    $parsedByFile[$file] = $entries
    # Every well-formed catalogue yields at least its own header entry, whose msgstr holds the header
    # fields — measured across all 49 committed catalogues, the smallest of which still parses to one.
    # So zero entries means the file could not be read or parsed, and without this the two states are
    # indistinguishable: an unreadable or malformed catalogue contributes no entries, raises no
    # violation, and is then counted among the files this script reports as validated.
    if ($entries.Count -eq 0) {
        $unparseable.Add($file)
        continue
    }

    $fileViolations = 0
    $fileFuzzyEntries = 0
    $fileEmptyEntries = 0

    foreach ($entry in $entries) {
        # Untranslated entries stay out of every count below; only the stale-entry check after
        # the loop reads them.
        if ([string]::IsNullOrWhiteSpace($entry.MsgStr)) {
            $fileEmptyEntries++
            continue
        }
        if ($entry.IsFuzzy) {
            $fuzzyEntries++
            $fileFuzzyEntries++
            continue
        }
        Write-Verbose "  Checking line $($entry.LineNumber)..."

        $hasViolation = Test-PlaceholderMatch -Entry $entry -FilePath $file -Violations $allViolations
        
        if ($hasViolation) {
            $fileViolations++
        }
    }
    
    $totalEntries += $entries.Count - $fileEmptyEntries
    $fileStats[$file] = @{
        Entries = $entries.Count - $fileFuzzyEntries - $fileEmptyEntries
        Violations = $fileViolations
    }
    
    if ($fileViolations -eq 0) {
        Write-Verbose "  ${fileName}: All entries valid"
    }
}

# Entries still active in a catalogue whose msgid the family template no longer carries. They are a
# warning, not a violation: the translation may be impeccable and the catalogue merely lag the
# English source, and the placeholder verdict stays a statement about the translation. A warning
# never reaches the violation count or the exit code, -ReportOnly or not.
# Stale entries are kept per catalogue, in the order the catalogues were validated: the display
# gives each one its own summary line, and a flat list would lose which catalogue the thousands of
# warnings are coming from.
$staleByCatalogue = [ordered]@{}
$templateKeys = @{}
foreach ($file in $filesToValidate) {
    $fileName = Split-Path -Leaf $file
    # The family template sits beside the catalogue and shares its name up to the language segment:
    # po/reports.de.po is checked against po/reports.pot. Catalogues named by language alone
    # (scripts/po/<lang>.po) have no such sibling and go to the placeholder checks alone.
    if ($fileName -notmatch '^(.+)\.[^.]+\.po$') {
        continue
    }
    $templateFile = Join-Path (Split-Path -Parent $file) ($Matches[1] + '.pot')
    if (-not (Test-Path -LiteralPath $templateFile -PathType Leaf)) {
        continue
    }
    if (-not $templateKeys.ContainsKey($templateFile)) {
        $templateEntries = @(Get-PoEntries -FilePath $templateFile)
        # A template that parses to no entries is unreadable. Built on its empty key set, every
        # entry of the family would be called stale, so this is the run's own failure, not the
        # translations'.
        if ($templateEntries.Count -eq 0) {
            # Remembered as unparseable, not left uncached: the family's next catalogue would
            # otherwise re-parse the template and report the same unreadable file once per member.
            $templateKeys[$templateFile] = $null
            $null = $unparseable.Add($templateFile)
            continue
        }
        $keys = [System.Collections.Generic.HashSet[string]]::new()
        foreach ($templateEntry in $templateEntries) {
            # The header entry's msgid is empty; [char]0 separates context from msgid because the
            # glossary and the metadata family carry a msgctxt and English text alone could tell
            # two keys' identical strings apart as one.
            if ($templateEntry.MsgId -ne '') {
                $null = $keys.Add($templateEntry.MsgCtxt + [char]0 + $templateEntry.MsgId)
            }
        }
        $templateKeys[$templateFile] = $keys
    }
    $keys = $templateKeys[$templateFile]
    if ($null -eq $keys) {
        # The family's template is the unparseable one; the catalogue's entries cannot be judged.
        continue
    }
    foreach ($entry in $parsedByFile[$file]) {
        # Active means not fuzzy (po4a renders no fuzzy entry) and not the header; obsolete entries
        # never reach the parser at all.
        if ($entry.IsFuzzy -or $entry.MsgId -eq '') {
            continue
        }
        if ($keys.Contains($entry.MsgCtxt + [char]0 + $entry.MsgId)) {
            continue
        }
        $suffix = if ([string]::IsNullOrWhiteSpace($entry.MsgStr)) { ' (untranslated)' } else { '' }
        $preview = Get-StringPreview -Text $entry.MsgId
        $templateName = Split-Path -Leaf $templateFile
        if (-not $staleByCatalogue.Contains($file)) {
            # The family and the language from the catalogue's own name -- the same split that found
            # its template beside it -- so the summary says "metadata, de" and not a path.
            $catalogueLeaf = Split-Path -Leaf $file
            $null = ($catalogueLeaf -match '^(.+)\.([^.]+)\.po$')
            $staleByCatalogue[$file] = @{
                Label = "$($Matches[1]), $($Matches[2])"
                Family = $Matches[1]
                Lines = [System.Collections.ArrayList]::new()
            }
        }
        $null = $staleByCatalogue[$file].Lines.Add(
            "${file}:$($entry.MsgIdLine):1: warning: msgid `"$preview`" stands active but $templateName no longer carries it$suffix.")
    }
}

# Display violations
$output = [System.Text.StringBuilder]::new()

# One summary line per catalogue with stale entries, then at most ten of its entries; a catalogue
# regenerating hundreds of strings would otherwise bury the violations under a wall of warnings.
# The rest goes to the verbose stream, which -Verbose turns on. Entries stand beneath their own
# catalogue's line, so that line carries no note. $notListedCount counts the stale entries of every
# repository-owned catalogue that overflowed the ten and so stand behind -Verbose: the end total's
# note names that count, and appears only where at least one catalogue overflowed -- never where
# every stale entry is listed. A Weblate-owned family's entries are not counted there: the family
# awaits the next drain pull request and Weblate is the only writer of its catalogues, so its
# individual entries name nothing this run could act on; one line per family counts its entries and
# languages, and the entries themselves go to the verbose stream.
$staleTotal = 0
$notListedCount = 0
$ownedStaleTotal = 0
$ownedStaleByFamily = [ordered]@{}
foreach ($staleCatalogue in $staleByCatalogue.Keys) {
    $catalogue = $staleByCatalogue[$staleCatalogue]
    $entryCount = $catalogue.Lines.Count
    if ($weblateOwned.Contains($catalogue.Family)) {
        $ownedStaleTotal += $entryCount
        if (-not $ownedStaleByFamily.Contains($catalogue.Family)) {
            $ownedStaleByFamily[$catalogue.Family] = @{ Entries = 0; Languages = 0 }
        }
        $ownedStaleByFamily[$catalogue.Family].Entries += $entryCount
        $ownedStaleByFamily[$catalogue.Family].Languages += 1
        Write-Verbose "$($catalogue.Label): $(Format-EntryCount $entryCount) stale active entries awaiting the Weblate drain"
        foreach ($staleLine in $catalogue.Lines) {
            Write-Verbose $staleLine
        }
        continue
    }
    $staleTotal += $entryCount
    $header = "$($catalogue.Label): $(Format-EntryCount $entryCount) stale active entries (warning only)"
    Write-Host $header -ForegroundColor Yellow
    $null = $output.AppendLine($header)
    $shown = [Math]::Min(10, $entryCount)
    for ($i = 0; $i -lt $shown; $i++) {
        Write-Host $catalogue.Lines[$i] -ForegroundColor Yellow
        $null = $output.AppendLine($catalogue.Lines[$i])
    }
    if ($entryCount -gt $shown) {
        $notListedCount += $entryCount - $shown
        if ($VerbosePreference -eq 'SilentlyContinue') {
            $moreLine = "… and $(Format-EntryCount ($entryCount - $shown)) more; -Verbose lists all"
            Write-Host $moreLine -ForegroundColor Yellow
            $null = $output.AppendLine($moreLine)
        }
        for ($i = $shown; $i -lt $entryCount; $i++) {
            Write-Verbose $catalogue.Lines[$i]
        }
    }
}
foreach ($ownedFamily in $ownedStaleByFamily.Keys) {
    $familyStale = $ownedStaleByFamily[$ownedFamily]
    $entryWord = if ($familyStale.Entries -eq 1) { 'entry' } else { 'entries' }
    $languageWord = if ($familyStale.Languages -eq 1) { 'language' } else { 'languages' }
    # The -OutputFile report names the waiting family too: its reader sees the summary count only,
    # which cannot say which catalogue is owed the drain — the base wrote the family per catalogue.
    $drainLine = "$($ownedFamily): $(Format-EntryCount $familyStale.Entries) stale active $entryWord in $($familyStale.Languages) $languageWord await the Weblate drain"
    Write-Host $drainLine -ForegroundColor DarkGray
    $null = $output.AppendLine($drainLine)
}

foreach ($violation in $allViolations) {
    $formattedViolation = Format-Violation -Violation $violation
    Write-Host $formattedViolation -ForegroundColor Red
    Write-Host
    
    $null = $output.AppendLine($formattedViolation)
    $null = $output.AppendLine()
}

# The repository-owned total counts every stale entry, but the listing above shows at most ten per
# catalogue. The note names how many stand behind -Verbose, and only when at least one catalogue
# overflowed ten -- never where every stale entry is listed. It is off at zero stale and under
# -Verbose, which lists every entry. The Weblate-owned entries counted apart from this total have a
# note of their own: the drain line of their family says behind which switch they stand.
$notListed = if ($notListedCount -gt 0 -and $VerbosePreference -eq 'SilentlyContinue') { ", of which $(Format-EntryCount $notListedCount) not listed" } else { '' }

# Summary
if (-not $Quiet) {
    Write-Host ("=" * 80) -ForegroundColor Cyan
    Write-Host "VALIDATION SUMMARY" -ForegroundColor Cyan
    Write-Host ("=" * 80) -ForegroundColor Cyan
    Write-Host
    Write-Host "Total entries validated: $($totalEntries - $fuzzyEntries)"
    Write-Host "Fuzzy entries not checked: $fuzzyEntries"
    Write-Host "Stale active entries (warning only): $(Format-EntryCount $staleTotal)$notListed" -ForegroundColor $(if ($staleTotal -eq 0) { 'Green' } else { 'Yellow' })
    if ($ownedStaleTotal -gt 0) {
        Write-Host "Stale active entries awaiting the Weblate drain: $(Format-EntryCount $ownedStaleTotal)" -ForegroundColor DarkGray
    }
    Write-Host "Total violations found: $($allViolations.Count)" -ForegroundColor $(if ($allViolations.Count -eq 0) { 'Green' } else { 'Red' })
    Write-Host
    
    # Violations by type
    if ($allViolations.Count -gt 0) {
        Write-Host "Violations by type:"
        $violationsByType = $allViolations | Group-Object -Property Type | Sort-Object -Property Count -Descending
        foreach ($group in $violationsByType) {
            Write-Host "  $($group.Name): $($group.Count)" -ForegroundColor Yellow
        }
        Write-Host
        
        # Files with violations
        Write-Host "Files with violations:"
        foreach ($file in $fileStats.Keys | Sort-Object) {
            $stats = $fileStats[$file]
            if ($stats.Violations -gt 0) {
                $fileName = Split-Path -Leaf $file
                Write-Host "  ${fileName}: $($stats.Violations) violation(s) in $($stats.Entries) entries" -ForegroundColor Yellow
            }
        }
    }
    else {
        Write-Host "All placeholder validations passed! ✓" -ForegroundColor Green
    }
    
    $null = $output.AppendLine("=" * 80)
    $null = $output.AppendLine("VALIDATION SUMMARY")
    $null = $output.AppendLine("=" * 80)
    $null = $output.AppendLine()
    $null = $output.AppendLine("Total entries validated: $($totalEntries - $fuzzyEntries)")
    $null = $output.AppendLine("Fuzzy entries not checked: $fuzzyEntries")
    $null = $output.AppendLine("Stale active entries (warning only): $(Format-EntryCount $staleTotal)$notListed")
    if ($ownedStaleTotal -gt 0) {
        $null = $output.AppendLine("Stale active entries awaiting the Weblate drain: $(Format-EntryCount $ownedStaleTotal)")
    }
    $null = $output.AppendLine("Total violations found: $($allViolations.Count)")
    $null = $output.AppendLine()
    
    if ($allViolations.Count -gt 0) {
        $null = $output.AppendLine("Violations by type:")
        $violationsByType = $allViolations | Group-Object -Property Type | Sort-Object -Property Count -Descending
        foreach ($group in $violationsByType) {
            $null = $output.AppendLine("  $($group.Name): $($group.Count)")
        }
        $null = $output.AppendLine()
        
        $null = $output.AppendLine("Files with violations:")
        foreach ($file in $fileStats.Keys | Sort-Object) {
            $stats = $fileStats[$file]
            if ($stats.Violations -gt 0) {
                $fileName = Split-Path -Leaf $file
                $null = $output.AppendLine("  ${fileName}: $($stats.Violations) violation(s) in $($stats.Entries) entries")
            }
        }
    }
}

# Write output file if specified
if ($OutputFile) {
    # Out-File appends [Environment]::NewLine after the string, producing a mixed file: LF inside the
    # accumulated report text and a lone CRLF at the end. Write the string verbatim instead.
    [System.IO.File]::WriteAllText(
        $OutputFile, ($output.ToString() -replace "`r`n", "`n"), [System.Text.UTF8Encoding]::new($false))
    Write-Host
    Write-Host "Results written to: $OutputFile" -ForegroundColor Cyan
}

# A catalogue that could not be parsed fails the run whatever -ReportOnly says: the switch waives the
# verdict on the translations, never the question of whether this script managed to read them.
if ($unparseable.Count -gt 0) {
    Write-Host
    foreach ($file in $unparseable) {
        Write-Host "${file}:1:1: error: parsed no entries — unreadable or not a PO file." -ForegroundColor Red
    }
    Write-Host "$($unparseable.Count) catalogue(s) could not be inspected; this run vouches for nothing." -ForegroundColor Red
    exit 1
}

# Two different things can go wrong here and they must not collapse into one exit code. Violations are
# a statement about the translations; matching no files at all is a statement about this script, and that
# one exits non-zero above regardless of -ReportOnly. Hence the policy lives here rather than in the
# caller: a workflow step waiving the failure with its own continue-on-error would waive both, and a gate
# reporting success having inspected nothing is the exact shape this repository has already been bitten
# by. The switch waives the violation count and nothing else.
if ($ReportOnly) {
    if ($allViolations.Count -gt 0) {
        Write-Host
        Write-Host "Reported only: $($allViolations.Count) violation(s) did not fail this run." -ForegroundColor Yellow
    }
    exit 0
}

# Violation count capped at 255 — an exit code cannot carry more.
$exitCode = [Math]::Min($allViolations.Count, 255)
exit $exitCode

#endregion
