#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for the report edition helpers: the preset reader, the reference dataset's
    department count, and the preset data the birth-weight-class and gestational-age-range
    editions render from.

.DESCRIPTION
    Covers the functions of Public/ReportEdition.ps1 and the class-range-edition entry of
    reports/Reference-Report/presets.json. The floor of 5 contributing departments a
    Reference Report edition may publish under is decided by the edition's design; this
    file pins what the helpers read, the builder decides whether to stop on it.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportEdition.Tests.ps1
#>

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '..') -Force
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..' '..')).Path
    $script:ReferencePresetsPath = Join-Path $RepoRoot 'reports/Reference-Report/presets.json'
}

Describe 'Get-NeoIPCReportPreset' {
    BeforeAll {
        $script:PresetsFile = Join-Path $TestDrive 'presets.json'
        @'
{
  "presets": {
    "default": {},
    "minimal": { "includeMethodsTexts": false },
    "with-comment": {
      "_comment": "not a parameter",
      "includeIntroductionTexts": false
    }
  }
}
'@ | Set-Content -LiteralPath $PresetsFile -Encoding utf8NoBOM
    }

    It 'reads the parameters of a named preset' {
        $preset = Get-NeoIPCReportPreset -PresetsFilePath $PresetsFile -Name 'minimal'
        $preset | Should -BeOfType [hashtable]
        $preset['includeMethodsTexts'] | Should -BeFalse
    }

    It 'returns a fresh hashtable every call, so a caller may edit it' {
        $first = Get-NeoIPCReportPreset -PresetsFilePath $PresetsFile -Name 'minimal'
        $first['added'] = 1
        $second = Get-NeoIPCReportPreset -PresetsFilePath $PresetsFile -Name 'minimal'
        $second.ContainsKey('added') | Should -BeFalse
    }

    It 'leaves out a comment key and keeps every parameter of the preset' {
        $preset = Get-NeoIPCReportPreset -PresetsFilePath $PresetsFile -Name 'with-comment'
        $preset.ContainsKey('_comment') | Should -BeFalse -Because 'the _comment key documents the file, it is no render parameter'
        $preset['includeIntroductionTexts'] | Should -BeFalse
    }

    It 'returns an empty hashtable for a preset that overrides nothing' {
        $preset = Get-NeoIPCReportPreset -PresetsFilePath $PresetsFile -Name 'default'
        @($preset.Keys).Count | Should -Be 0
    }

    It 'names the available presets when it is given a name the file lacks' {
        $errorRecords = @()
        { Get-NeoIPCReportPreset -PresetsFilePath $PresetsFile -Name 'no-such' -ErrorAction SilentlyContinue -ErrorVariable errorRecords } |
            Should -Throw
        ($errorRecords | Out-String) + $Error[0].ToString() | Should -Match 'default'
    }

    It 'refuses a presets file without a presets object' {
        $broken = Join-Path $TestDrive 'broken.json'
        '{"unexpected": {}}' | Set-Content -LiteralPath $broken -Encoding utf8NoBOM
        { Get-NeoIPCReportPreset -PresetsFilePath $broken -Name 'minimal' } | Should -Throw
    }
}

Describe 'Get-NeoIPCReferenceDatasetDepartmentCount' {
    # R decodes the serialized dataset, so these cases run only where Rscript is present.
    # Decided during discovery, so that it can gate -Skip.
    $script:RscriptAvailable = [bool](Get-Command -Name Rscript -ErrorAction SilentlyContinue)

    BeforeAll {
        function New-NeoIPCFailingRscriptStub {
            # Writes an executable that prints the given lines and exits with the given code,
            # shadowing Rscript on PATH. A PATH lookup on Windows takes Rscript.cmd through
            # PATHEXT; on Unix it takes only the bare name with the executable bit, and its
            # shebang needs LF endings.
            param(
                [string]$Directory,
                [string[]]$StdoutLines = @(),
                [string[]]$StderrLines = @(),
                [Parameter(Mandatory)][int]$ExitCode
            )
            New-Item -ItemType Directory -Path $Directory | Out-Null
            if ($IsWindows) {
                $lines = @('@echo off') + @($StderrLines | ForEach-Object { "echo $_ 1>&2" }) +
                    @($StdoutLines | ForEach-Object { "echo $_" }) + @("exit /b $ExitCode")
                ($lines -join "`r`n") | Set-Content -LiteralPath (Join-Path $Directory 'Rscript.cmd') -Encoding ascii
            } else {
                $lines = @('#!/bin/sh')
                foreach ($line in $StderrLines) {
                    $lines += "echo '$($line.Replace("'", "'\''"))' >&2"
                }
                foreach ($line in $StdoutLines) {
                    $lines += "echo '$($line.Replace("'", "'\''"))'"
                }
                $lines += "exit $ExitCode"
                ($lines -join "`n") | Set-Content -LiteralPath (Join-Path $Directory 'Rscript') -Encoding ascii
                chmod +x (Join-Path $Directory 'Rscript')
            }
            return $Directory
        }
    }

    BeforeAll {
        # The fixtures come from serializeJSON's own writer, run in R now. The serialized
        # shape belongs to the installed jsonlite and has shifted across package versions,
        # so a hand-written fixture can pin a shape no writer writes.
        $gen = Join-Path $TestDrive 'make-datasets.R'
        @'
args <- commandArgs(trailingOnly = TRUE)
ds <- structure(list(n_departments = 26L, metadata = list(period = "2024-2025")),
                class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))
writeLines(jsonlite::serializeJSON(ds), args[[1]])
nodata <- structure(list(metadata = list(period = "2024-2025")),
                    class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))
writeLines(jsonlite::serializeJSON(nodata), args[[2]])
wrong <- structure(list(n_departments = "5"),
                   class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))
writeLines(jsonlite::serializeJSON(wrong), args[[3]])
huge <- structure(list(n_departments = 9999999999),
                  class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))
writeLines(jsonlite::serializeJSON(huge), args[[4]])
partial <- structure(list(n_departments_contributing = 7L),
                     class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))
writeLines(jsonlite::serializeJSON(partial), args[[5]])
writeLines(jsonlite::serializeJSON(5L), args[[6]])
'@ | Set-Content -LiteralPath $gen -Encoding utf8NoBOM
        $script:WithCount = Join-Path $TestDrive 'with-count.json'
        $script:WithoutCount = Join-Path $TestDrive 'without-count.json'
        $script:WrongType = Join-Path $TestDrive 'wrong-type.json'
        $script:HugeCount = Join-Path $TestDrive 'huge-count.json'
        $script:PartialName = Join-Path $TestDrive 'partial-name.json'
        $script:ScalarContent = Join-Path $TestDrive 'scalar-content.json'
        $script:PlainJson = Join-Path $TestDrive 'plain.json'
        $script:Garbage = Join-Path $TestDrive 'garbage.txt'
        '{"n_departments": 26}' | Set-Content -LiteralPath $PlainJson -Encoding utf8NoBOM
        'not json at all' | Set-Content -LiteralPath $Garbage -Encoding utf8NoBOM
        if (Get-Command -Name Rscript -ErrorAction SilentlyContinue) {
            & Rscript --vanilla $gen $WithCount $WithoutCount $WrongType $HugeCount $PartialName $ScalarContent
            if ($LASTEXITCODE -ne 0) {
                throw "The R fixture writer failed with exit code $LASTEXITCODE."
            }
        }
    }

    It 'reads the department count out of a dataset as its own writer serializes it' -Skip:(-not $script:RscriptAvailable) {
        Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $WithCount | Should -Be 26
    }

    It 'stops with an error that names the file on a serialized dataset that carries no count' -Skip:(-not $script:RscriptAvailable) {
        $message = ''
        try { Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $WithoutCount } catch { $message = $_.Exception.Message }
        $message | Should -Not -BeNullOrEmpty
        $message | Should -Match ([regex]::Escape([System.IO.Path]::GetFileName($WithoutCount))) -Because 'the operator must see which file lacks the count'
    }

    It 'refuses a plain JSON document that is no serialized dataset' -Skip:(-not $script:RscriptAvailable) {
        $message = ''
        try { Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $PlainJson } catch { $message = $_.Exception.Message }
        $message | Should -Match ([regex]::Escape([System.IO.Path]::GetFileName($PlainJson))) -Because 'a gate may not count a document R cannot unserialize'
    }

    It 'refuses a dataset whose count is no number' -Skip:(-not $script:RscriptAvailable) {
        $message = ''
        try { Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $WrongType } catch { $message = $_.Exception.Message }
        $message | Should -Match ([regex]::Escape([System.IO.Path]::GetFileName($WrongType))) -Because 'a string that looks like a number is not a count'
    }

    It 'refuses a count no whole department count can be' -Skip:(-not $script:RscriptAvailable) {
        $message = ''
        try { Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $HugeCount } catch { $message = $_.Exception.Message }
        $message | Should -Match ([regex]::Escape([System.IO.Path]::GetFileName($HugeCount))) -Because 'a value beyond the range of department counts must refuse by naming the file, not by a cast error'
    }

    It 'refuses a field whose name only starts like n_departments' -Skip:(-not $script:RscriptAvailable) {
        # R's $ matches list names partially; the reader must not.
        $message = ''
        try { Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $PartialName } catch { $message = $_.Exception.Message }
        $message | Should -Match ([regex]::Escape([System.IO.Path]::GetFileName($PartialName))) -Because 'n_departments_contributing is no n_departments'
        $message | Should -Match 'n_departments' -Because 'the refusal says which field is missing'
    }

    It 'quotes R''s own message for serialized content that is no list' -Skip:(-not $script:RscriptAvailable) {
        # A serialized scalar unserializes successfully and fails only in the extraction;
        # the decoder must isolate that too. The failing call's stderr dump repeats the
        # extraction expression in every locale; R's condition message does not.
        $message = ''
        try { Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $ScalarContent } catch { $message = $_.Exception.Message }
        $message | Should -Match ([regex]::Escape([System.IO.Path]::GetFileName($ScalarContent))) -Because 'the operator must see which file is no dataset'
        $message | Should -Match 'not a serialized reference dataset' -Because 'content that is no list is no dataset'
        $message | Should -Not -Match 'dataset\[\[' -Because "the refusal quotes the message R isolates, not the stderr dump of the failing call: $message"
    }

    It 'reports the missing field itself when native failures throw' -Skip:(-not $script:RscriptAvailable) {
        # The exit codes are the diagnosis, so the reader turns the native-command error
        # preference off around its Rscript call; a machine-wide Stop preference may not
        # throw over them. The module function resolves both preferences from global
        # scope, not the caller's, so the test sets globals and restores them.
        $savedNative = $PSNativeCommandUseErrorActionPreference
        $savedEap = $ErrorActionPreference
        $message = ''
        try {
            $Global:PSNativeCommandUseErrorActionPreference = $true
            $Global:ErrorActionPreference = 'Stop'
            Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $WithoutCount
        } catch { $message = $_.Exception.Message } finally {
            $Global:PSNativeCommandUseErrorActionPreference = $savedNative
            $Global:ErrorActionPreference = $savedEap
        }
        $message | Should -Match 'carries no n_departments field' -Because 'the diagnosis survives a Stop preference, which a bare exit code would not'
    }

    It 'keeps the quoted parser failure free of its caret padding' -Skip:(-not $script:RscriptAvailable) {
        # jsonlite reports a lexical error over several lines with a caret display, whose
        # padding would read as runs of spaces once the refusal joins the lines.
        $message = ''
        try { Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $Garbage } catch { $message = $_.Exception.Message }
        $message | Should -Match 'not a serialized reference dataset' -Because 'text that is no serialized dataset is refused as such'
        $message | Should -Not -Match '  ' -Because "the quoted message carries no run of padding spaces: $message"
    }

    It 'quotes the error R isolates, not the startup warning it puts on stderr' -Skip:(-not $script:RscriptAvailable) {
        # R prints startup warnings on stderr before anything the decoder says; the decoder
        # prints its own failure on stdout under status 6, so that and not the warning is
        # what the refusal quotes. The stub plays that R: warning on stderr first, error
        # on stdout, status 6.
        $stubDir = New-NeoIPCFailingRscriptStub -Directory (Join-Path $TestDrive 'stub-status6') `
            -StderrLines @('During startup - Warning messages:') -StdoutLines @('cannot open the connection at line 3') -ExitCode 6
        $savedPath = $env:PATH
        try {
            $env:PATH = "$stubDir$([System.IO.Path]::PathSeparator)$savedPath"
            $message = ''
            try { Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $WithCount } catch { $message = $_.Exception.Message }
            $message | Should -Match 'cannot open the connection' -Because "the refusal quotes the message R isolates on stdout: $message"
            $message | Should -Not -Match 'During startup' -Because 'the startup warning on stderr is no diagnosis'
        } finally {
            $env:PATH = $savedPath
        }
    }

    It 'names jsonlite when R lacks it' -Skip:(-not $script:RscriptAvailable) {
        $stubDir = New-NeoIPCFailingRscriptStub -Directory (Join-Path $TestDrive 'stub-status5') `
            -ExitCode 5
        $savedPath = $env:PATH
        try {
            $env:PATH = "$stubDir$([System.IO.Path]::PathSeparator)$savedPath"
            $message = ''
            try { Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $WithCount } catch { $message = $_.Exception.Message }
            $message | Should -Match 'jsonlite' -Because "an R without the package is the lacking environment, not a bad dataset: $message"
            $message | Should -Not -Match 'not a serialized' -Because 'the file is not at fault in this failure'
        } finally {
            $env:PATH = $savedPath
        }
    }

    It 'quotes the error on stderr when the Rscript call itself fails' -Skip:(-not $script:RscriptAvailable) {
        $stubDir = New-NeoIPCFailingRscriptStub -Directory (Join-Path $TestDrive 'stub-crash') `
            -StderrLines @('Fatal error: R cannot start') -ExitCode 1
        $savedPath = $env:PATH
        try {
            $env:PATH = "$stubDir$([System.IO.Path]::PathSeparator)$savedPath"
            $message = ''
            try { Get-NeoIPCReferenceDatasetDepartmentCount -DatasetFilePath $WithCount } catch { $message = $_.Exception.Message }
            $message | Should -Match 'R cannot start' -Because "the last resort quotes what the failing call reported: $message"
        } finally {
            $env:PATH = $savedPath
        }
    }
}

Describe 'Get-NeoIPCReferenceDatasetEdition' {
    $script:RscriptAvailable = [bool](Get-Command -Name Rscript -ErrorAction SilentlyContinue)

    BeforeAll {
        $script:EditionTable = Join-Path $RepoRoot 'reports/common/reference-editions.R'
        $gen = Join-Path $TestDrive 'make-edition-datasets.R'
        @'
args <- commandArgs(trailingOnly = TRUE)
write <- function(path, ..., withheld = data.frame(cell = integer()), stamp = NULL) {
  writeLines(jsonlite::serializeJSON(structure(
    list(n_departments = 26L, withheld = withheld,
         metadata = list(dataset_options = list(...), edition_withholding = stamp,
                         effective_analysis_period_is_whole_range_import = TRUE)),
    class = c("neoipcr_ref_ds", "neoipcr_rep_ds", "list"))), path)
}
write(args[[1]], include_test_data = FALSE)
write(args[[2]], gestational_age_from = 28L, gestational_age_to = 31L)
write(args[[3]], birth_weight_from = 500L, birth_weight_to = 1499L)
write(args[[4]], gestational_age_from = 28L, gestational_age_to = 31L, withheld = NULL)
write(args[[5]], gestational_age_from = 28L, gestational_age_to = 31L, stamp = "unwithheld")
'@ | Set-Content -LiteralPath $gen -Encoding utf8NoBOM
        $script:OverallDataset = Join-Path $TestDrive 'edition-overall.json'
        $script:RangeDataset = Join-Path $TestDrive 'edition-range.json'
        $script:OtherDataset = Join-Path $TestDrive 'edition-other.json'
        $script:EarlierDataset = Join-Path $TestDrive 'edition-earlier.json'
        $script:TwinDataset = Join-Path $TestDrive 'edition-twin.json'
        $script:NoDataset = Join-Path $TestDrive 'edition-none.json'
        'not json at all' | Set-Content -LiteralPath $NoDataset -Encoding utf8NoBOM
        if (Get-Command -Name Rscript -ErrorAction SilentlyContinue) {
            & Rscript --vanilla $gen $OverallDataset $RangeDataset $OtherDataset $EarlierDataset $TwinDataset
            if ($LASTEXITCODE -ne 0) {
                throw "The R fixture writer failed with exit code $LASTEXITCODE."
            }
        }
    }

    It 'names the published report whose bounds the dataset stores' -Skip:(-not $script:RscriptAvailable) {
        Get-NeoIPCReferenceDatasetEdition -DatasetFilePath $OverallDataset -EditionTableFilePath $EditionTable | Should -BeExactly 'overall'
        Get-NeoIPCReferenceDatasetEdition -DatasetFilePath $RangeDataset -EditionTableFilePath $EditionTable | Should -BeExactly '28-31-weeks'
    }

    It 'tells bounds that no published report has from those of one' -Skip:(-not $script:RscriptAvailable) {
        Get-NeoIPCReferenceDatasetEdition -DatasetFilePath $OtherDataset -EditionTableFilePath $EditionTable | Should -BeExactly 'other'
    }

    It 'takes neither a dataset without any withholding nor a twin for the published report of its bounds' -Skip:(-not $script:RscriptAvailable) {
        Get-NeoIPCReferenceDatasetEdition -DatasetFilePath $EarlierDataset -EditionTableFilePath $EditionTable | Should -BeExactly 'other'
        Get-NeoIPCReferenceDatasetEdition -DatasetFilePath $TwinDataset -EditionTableFilePath $EditionTable | Should -BeExactly 'unwithheld'
    }

    It 'names a reference''s bounds for the file name of a Partner Report, published or not' -Skip:(-not $script:RscriptAvailable) {
        Get-NeoIPCComparedReferenceName -DatasetFilePath $OverallDataset -EditionTableFilePath $EditionTable | Should -BeExactly 'overall'
        Get-NeoIPCComparedReferenceName -DatasetFilePath $RangeDataset -EditionTableFilePath $EditionTable | Should -BeExactly '28-31-weeks'
        Get-NeoIPCComparedReferenceName -DatasetFilePath $OtherDataset -EditionTableFilePath $EditionTable | Should -BeExactly '500-1499-g'
    }

    It 'stops with an error that names the file on what is no serialized dataset' -Skip:(-not $script:RscriptAvailable) {
        { Get-NeoIPCReferenceDatasetEdition -DatasetFilePath $NoDataset -EditionTableFilePath $EditionTable } |
            Should -Throw "*'edition-none.json'*"
        # Also where a failing native command throws by itself, as the caller's session may have it.
        $savedNative = $PSNativeCommandUseErrorActionPreference
        $savedEap = $ErrorActionPreference
        try {
            $Global:PSNativeCommandUseErrorActionPreference = $true
            $Global:ErrorActionPreference = 'Stop'
            { Get-NeoIPCReferenceDatasetEdition -DatasetFilePath $NoDataset -EditionTableFilePath $EditionTable } |
                Should -Throw "*'edition-none.json'*"
        } finally {
            $Global:PSNativeCommandUseErrorActionPreference = $savedNative
            $Global:ErrorActionPreference = $savedEap
        }
    }

    It 'names a file that does not exist' {
        { Get-NeoIPCReferenceDatasetEdition -DatasetFilePath (Join-Path $TestDrive 'absent.json') -EditionTableFilePath $EditionTable } |
            Should -Throw "*absent.json*does not exist*"
    }
}

Describe 'Test-NeoIPCPathWithin' {
    BeforeAll {
        $script:Outer = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'outer/inner')).Parent.FullName
        # A symbolic link needs a privilege on Windows that a junction does without.
        $linkType = $IsWindows ? 'Junction' : 'SymbolicLink'
        $script:Link = Join-Path $TestDrive 'link'
        New-Item -ItemType $linkType -Path $Link -Target (Join-Path $Outer 'inner') | Out-Null
        $script:LinkToLink = Join-Path $TestDrive 'link-to-link'
        New-Item -ItemType $linkType -Path $LinkToLink -Target $Link | Out-Null
        # Its target is a folder of its own, on a path that leads through a link.
        $null = New-Item -ItemType Directory -Path (Join-Path $Outer 'inner/deeper')
        $script:LinkThroughLink = Join-Path $TestDrive 'link-through-link'
        New-Item -ItemType $linkType -Path $LinkThroughLink -Target (Join-Path $Link 'deeper') | Out-Null
    }

    It 'finds the directory itself and whatever lies below it, there or not' {
        foreach ($path in $Outer, "$Outer$([System.IO.Path]::DirectorySeparatorChar)", (Join-Path $Outer 'inner'), (Join-Path $Outer 'not/there/yet')) {
            Test-NeoIPCPathWithin -Path $path -Directory $Outer | Should -BeTrue -Because $path
        }
    }

    It 'follows links on either path' {
        foreach ($path in $Link, $LinkToLink, $LinkThroughLink, (Join-Path $LinkToLink 'not/there/yet')) {
            Test-NeoIPCPathWithin -Path $path -Directory $Outer | Should -BeTrue -Because $path
        }
        Test-NeoIPCPathWithin -Path (Join-Path $Outer 'inner/twins') -Directory $LinkToLink | Should -BeTrue
    }

    It 'finds a folder that a link in the directory leads to, by that link and by a link to it, and not by its own path' {
        $linkType = $IsWindows ? 'Junction' : 'SymbolicLink'
        $elsewhere = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'elsewhere')).FullName
        $leadsOut = Join-Path $Outer 'leads-out'
        New-Item -ItemType $linkType -Path $leadsOut -Target $elsewhere | Out-Null
        $leadsThere = Join-Path $TestDrive 'leads-there'
        New-Item -ItemType $linkType -Path $leadsThere -Target $leadsOut | Out-Null
        foreach ($path in $leadsOut, (Join-Path $leadsOut 'twins'), $leadsThere, (Join-Path $leadsThere 'twins')) {
            Test-NeoIPCPathWithin -Path $path -Directory $Outer | Should -BeTrue -Because $path
        }
        Test-NeoIPCPathWithin -Path $elsewhere -Directory $Outer | Should -BeFalse
    }

    It 'takes a folder as it is written where its rights keep it from being asked' -Skip:(-not $IsWindows) {
        $closed = Join-Path $TestDrive 'closed-link'
        New-Item -ItemType Junction -Path $closed -Target (Join-Path $Outer 'inner') | Out-Null
        $user = "*$([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value)"
        try {
            icacls $closed /deny "${user}:(R)" /L | Out-Null
            Test-NeoIPCPathWithin -Path (Join-Path $closed 'twins') -Directory $Outer | Should -BeFalse
            Test-NeoIPCPathWithin -Path (Join-Path $closed 'twins') -Directory $closed | Should -BeTrue
        } finally {
            icacls $closed /remove:d $user /L | Out-Null
        }
    }

    # Unix takes no such link for a folder, so the path counts as it is written there, and the folder cannot be made.
    It 'refuses a path through <What>' -Skip:(-not $IsWindows) -ForEach @(
        @{ What = 'a link that leads to itself'; Links = @{ self = 'self' } }
        @{ What = 'two links that lead to each other'; Links = @{ there = 'back'; back = 'there' } }
    ) {
        # A thread of its own, since a search without an end would hold up the whole run.
        $job = $null
        try {
            foreach ($link in $Links.GetEnumerator()) {
                cmd /c mklink /J (Join-Path $TestDrive $link.Key) (Join-Path $TestDrive $link.Value) | Out-Null
            }
            $module = Join-Path $PSScriptRoot '..'
            $looped = Join-Path $TestDrive "$(@($Links.Keys)[0])/twins"
            $job = Start-ThreadJob {
                Import-Module $using:module
                try { Test-NeoIPCPathWithin -Path $using:looped -Directory $using:Outer } catch { "$_" }
                try { Test-NeoIPCPathWithin -Path $using:Outer -Directory $using:looped } catch { "$_" }
            }
            $job | Wait-Job -Timeout 60 | Should -Not -BeNullOrEmpty -Because 'the search has an end'
            $said = @($job | Receive-Job)
            $said | Should -HaveCount 2
            $said | Should -BeLike "The link '*' leads back to itself*"
        } finally {
            if ($job) { $job | Remove-Job -Force }
            foreach ($link in $Links.Keys) { [System.IO.Directory]::Delete((Join-Path $TestDrive $link)) }
        }
    }

    It 'takes neither the parent, a folder whose name begins alike, nor one named with dots for a part of it' {
        foreach ($path in (Split-Path -Parent $Outer), "$Outer-audit", (Join-Path $TestDrive '..outer')) {
            Test-NeoIPCPathWithin -Path $path -Directory $Outer | Should -BeFalse -Because $path
        }
        Test-NeoIPCPathWithin -Path (Join-Path $Outer '..twins') -Directory $Outer | Should -BeTrue
    }
}

Describe 'Test-NeoIPCFolderWithin' {
    BeforeAll {
        $script:Published = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'published/below/further')).Parent.Parent.FullName
        $script:Beside = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'published-audit')).FullName
    }

    It 'finds the directory itself and a folder at any depth of it, and leaves no file behind' {
        foreach ($path in $Published, (Join-Path $Published 'below'), (Join-Path $Published 'below/further')) {
            Test-NeoIPCFolderWithin -Path $path -Directory $Published | Should -BeTrue -Because $path
        }
        foreach ($path in $Beside, (Split-Path -Parent $Published)) {
            Test-NeoIPCFolderWithin -Path $path -Directory $Published | Should -BeFalse -Because $path
        }
        @(Get-ChildItem -LiteralPath $TestDrive -Recurse -Force -Filter '*probe*') | Should -BeNullOrEmpty
    }

    It 'finds it where the two paths have different roots, which the paths do not tell' -Skip:(-not $IsWindows) {
        $path = "\\?\$(Join-Path $Published 'below')"
        Test-NeoIPCPathWithin -Path $path -Directory $Published | Should -BeFalse
        Test-NeoIPCFolderWithin -Path $path -Directory $Published | Should -BeTrue
        Test-NeoIPCFolderWithin -Path "\\?\$Beside" -Directory $Published | Should -BeFalse
    }

    It 'finds a folder whose own path begins below the directory' {
        # As a drive or a share does that is made for a folder there; a link stands in for one.
        $path = Join-Path $TestDrive 'begins-below'
        New-Item -ItemType ($IsWindows ? 'Junction' : 'SymbolicLink') -Path $path -Target (Join-Path $Published 'below') | Out-Null
        Test-NeoIPCFolderWithin -Path $path -Directory $Published | Should -BeTrue
    }

    It 'finds it there also <What>' -Skip:(-not $IsWindows) -ForEach @(
        @{ What = 'where it may not be listed'; Shut = 'shut'; Below = 'shut' }
        @{ What = 'below a folder that may not be listed'; Shut = 'shut-above'; Below = 'shut-above/drop' }
    ) {
        $path = (New-Item -ItemType Directory -Force -Path (Join-Path $Published $Below)).FullName
        $target = Join-Path $Published $Shut
        $user = "*$([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value)"
        try {
            icacls $target /deny "${user}:(RD)" | Out-Null
            Test-NeoIPCFolderWithin -Path "\\?\$path" -Directory $Published | Should -BeTrue
            Test-NeoIPCFolderWithin -Path "\\?\$Beside" -Directory $Published | Should -BeFalse
        } finally {
            icacls $target /remove:d $user | Out-Null
        }
        @(Get-ChildItem -LiteralPath $TestDrive -Recurse -Force -Filter '*probe*') | Should -BeNullOrEmpty
    }

    It 'names a folder that takes no file' {
        { Test-NeoIPCFolderWithin -Path (Join-Path $TestDrive 'not-there') -Directory $Published } |
            Should -Throw "*not-there' takes no file*"
    }
}

Describe 'Assert-NeoIPCFolderWritable' {
    BeforeAll {
        $script:Folder = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'takes-files')).FullName
    }

    It 'takes a folder with every right, and leaves no file behind' {
        { Assert-NeoIPCFolderWritable -Path $Folder } | Should -Not -Throw
        { Assert-NeoIPCFolderWritable -Path $Folder -Renaming } | Should -Not -Throw
        Get-ChildItem -LiteralPath $Folder -Force | Should -BeNullOrEmpty
    }

    It 'names a folder that takes no file' {
        { Assert-NeoIPCFolderWritable -Path (Join-Path $TestDrive 'not-there') } | Should -Throw "*not-there' takes no file*"
    }

    It 'refuses a folder that lets nothing be renamed only where the caller renames, and names the file that stays' -Skip:(-not $IsWindows) {
        $user = "*$([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value)"
        try {
            icacls $Folder /deny "${user}:(OI)(CI)(DE,DC)" | Out-Null
            { Assert-NeoIPCFolderWritable -Path $Folder -WarningVariable script:said -WarningAction SilentlyContinue } | Should -Not -Throw
            "$said" | Should -BeLike "*stays, since its folder lets nothing be deleted*"
            { Assert-NeoIPCFolderWritable -Path $Folder -Renaming -WarningAction SilentlyContinue } | Should -Throw '*lets it not be renamed*'
        } finally {
            icacls $Folder /remove:d $user /T | Out-Null
        }
    }
}

Describe 'The Reference Report edition preset' {
    It 'carries a class-range-edition preset' {
        $presets = ((Get-Content -LiteralPath $ReferencePresetsPath -Raw) | ConvertFrom-Json).presets
        $presets.PSObject.Properties.Name | Should -Contain 'class-range-edition'
    }

    It 'withholds every part the edition of a class or range does not print' {
        $edition = ((Get-Content -LiteralPath $ReferencePresetsPath -Raw) | ConvertFrom-Json).presets.'class-range-edition'
        # The editions print the overview, the case-mix figures, the incidence densities,
        # the device-associated rates, and the risk densities, and leave out the validation
        # summary, the agent-per-infection and infectious-agent-detection rates, and the
        # surgery and SSI rate tables. The antibiotic utilisation, resistance, and
        # secondary-BSI tables are off in the document defaults, so the preset sets only
        # the five parts it withholds.
        $edition.includeValidationSummaryTable | Should -BeFalse
        $edition.includeAgentPerInfectionRateTable | Should -BeFalse
        $edition.includeInfectiousAgentDetectionRateTable | Should -BeFalse
        $edition.includeSurgicalProcedureRateTable | Should -BeFalse
        $edition.includeSsiRateTable | Should -BeFalse
    }

    It 'lists no parameter that the Reference Report document does not declare' -Skip:(-not (Get-Module -ListAvailable powershell-yaml)) {
        # The document's parameter block is YAML, so it is read with the YAML parser the
        # module tests use elsewhere, not with a regex over its text.
        Import-Module powershell-yaml
        $lines = Get-Content -LiteralPath (Join-Path $RepoRoot 'reports/Reference-Report/Reference-Report.qmd')
        $open = [Array]::FindIndex([string[]]$lines, [Predicate[string]] { param($l) $l -match '^---\s*$' })
        if ($open -lt 0) { throw 'the Reference Report document carries no YAML frontmatter to read its parameters from' }
        $close = -1
        for ($i = $open + 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match '^---\s*$') { $close = $i; break }
        }
        if ($close -lt 0) { throw 'the Reference Report document has no closing YAML frontmatter marker' }
        $document = ConvertFrom-Yaml (($lines[($open + 1)..($close - 1)] -join [Environment]::NewLine))
        $declared = @($document.params.Keys)
        $edition = ((Get-Content -LiteralPath $ReferencePresetsPath -Raw) | ConvertFrom-Json).presets.'class-range-edition'
        foreach ($key in @($edition.PSObject.Properties.Name)) {
            $declared | Should -Contain $key -Because 'the preset may only set a parameter the document declares'
        }
    }

    It 'keeps the preset a pure diff of the document defaults' {
        $edition = ((Get-Content -LiteralPath $ReferencePresetsPath -Raw) | ConvertFrom-Json).presets.'class-range-edition'
        @($edition.PSObject.Properties.Name) | Should -Not -Contain 'includeSecondaryBsiRateTable' -Because 'the document default already keeps it off'
        @($edition.PSObject.Properties.Name) | Should -Not -Contain 'includeAntibioticUtilisationTable' -Because 'the edition stays off where the document default is off; only the overall report enables it, by parameter'
    }
}

Describe 'Resolve-NeoIPCReferenceEditionDoi' {
    BeforeAll {
        $script:Slugs = @('overall', '500-999-g', '24-27-weeks')
        $script:Complete = @('24-27-weeks=10.5281/zenodo.3', 'overall=10.5281/zenodo.1', '500-999-g=10.5281/zenodo.2')
    }

    It 'gives each edition its DOI in the order of the set, whether the entries come as an array or joined by commas' {
        foreach ($value in $Complete, @($Complete -join ','), @(($Complete -join ', '))) {
            $dois = Resolve-NeoIPCReferenceEditionDoi -Value $value -Slug $Slugs
            @($dois.Keys) | Should -BeExactly $Slugs
            @($dois.Values) | Should -BeExactly @('10.5281/zenodo.1', '10.5281/zenodo.2', '10.5281/zenodo.3')
        }
    }

    It 'takes an edition without a DOI only where the call says so' {
        $dois = Resolve-NeoIPCReferenceEditionDoi -Value 'overall=10.5281/zenodo.1', '500-999-g=', '24-27-weeks=10.5281/zenodo.3' -Slug $Slugs
        $dois['500-999-g'] | Should -BeExactly ''
        { Resolve-NeoIPCReferenceEditionDoi -Value $Complete[0, 1] -Slug $Slugs } |
            Should -Throw '*No DOI is given for: 500-999-g.*' -Because 'a report would print without its DOI and nobody would notice'
    }

    It 'keeps a comma that belongs to a DOI' {
        $dois = Resolve-NeoIPCReferenceEditionDoi -Value 'overall=10.1000/a,b,500-999-g=10.1000/c' -Slug 'overall', '500-999-g'
        $dois['overall'] | Should -BeExactly '10.1000/a,b'
        $dois['500-999-g'] | Should -BeExactly '10.1000/c'
    }

    It 'refuses <What>' -ForEach @(
        @{ What = 'an edition the set does not hold'; Entry = '999-g=10.5281/zenodo.9'; Message = "*'999-g' is no edition of the set.*" }
        @{ What = 'an edition in another case'; Entry = 'Overall=10.5281/zenodo.9'; Message = "*'Overall' is no edition of the set.*" }
        @{ What = 'an edition given twice'; Entry = 'overall=10.5281/zenodo.9'; Message = "*'overall' is given two DOIs.*" }
        @{ What = 'an entry without an edition'; Entry = '10.5281/zenodo.9'; Message = '*is not of the form slug=doi.*' }
    ) {
        { Resolve-NeoIPCReferenceEditionDoi -Value (@($Complete) + $Entry) -Slug $Slugs } | Should -Throw $Message
    }

    It 'refuses the value <Doi>, which the citation would print after its own "doi:"' -ForEach @(
        @{ Doi = 'https://doi.org/10.5281/zenodo.1' }
        @{ Doi = 'doi:10.5281/zenodo.1' }
        @{ Doi = 'zenodo.1' }
        @{ Doi = '10.5281/zenodo.1,' }
    ) {
        { Resolve-NeoIPCReferenceEditionDoi -Value "overall=$Doi" -Slug 'overall' } | Should -Throw '*is no bare DOI*'
    }

    It 'refuses one DOI for two reports' {
        { Resolve-NeoIPCReferenceEditionDoi -Value 'overall=10.5281/zenodo.1', '500-999-g=10.5281/ZENODO.1' -Slug 'overall', '500-999-g' } |
            Should -Throw '*is given to two editions*'
    }
}

Describe 'Get-NeoIPCReferenceEditionPresetConflict' {
    It 'names every parameter an edition-set build cannot forward' {
        $preset = @{
            BirthWeightFrom = 500
            BirthWeightTo = 999
            GestationWeeksFrom = 28
            GestationWeeksTo = 31
            Edition = 'overall=out.json'
            file = 'single.json'
        }
        $conflicts = @(Get-NeoIPCReferenceEditionPresetConflict -PresetParameters $preset)
        @($conflicts | Sort-Object) | Should -BeExactly @($preset.Keys | Sort-Object) -Because 'the bound import, the edition specification, and the single --file output are each named, the file key in the spelling the preset carries it'
    }

    It 'names a key whose value would reach the child as another option' {
        $preset = @{ includeValidationSummaryTable = $false; departmentFilter = '--edition=overall=bad.json' }
        $conflicts = @(Get-NeoIPCReferenceEditionPresetConflict -PresetParameters $preset)
        $conflicts | Should -BeExactly 'departmentFilter' -Because 'the value starting with -- would reach the child as an option token of its own, whatever key carried it'
        $shortForm = @{ departmentFilter = '-t' }
        @(Get-NeoIPCReferenceEditionPresetConflict -PresetParameters $shortForm) |
            Should -BeExactly 'departmentFilter' -Because 'a value starting with a single dash leaves the preceding option valueless and binds as a short option of its own, the child parser reading a following token that starts with a dash as no value'
    }

    It 'names nothing for a preset an edition-set build can forward whole' {
        $preset = Get-NeoIPCReportPreset -PresetsFilePath $ReferencePresetsPath -Name 'class-range-edition'
        @(Get-NeoIPCReferenceEditionPresetConflict -PresetParameters $preset) |
            Should -BeNullOrEmpty -Because 'the class and range preset holds only table switches, none of them an option the child reads as its own'
    }

    It 'names a bound-import key whatever case the preset spells it in' {
        $conflicts = @(Get-NeoIPCReferenceEditionPresetConflict -PresetParameters @{ birthweightfrom = 500 })
        $conflicts | Should -BeExactly 'birthweightfrom' -Because 'PowerShell hashtables match keys case-insensitively, and a spelling the child would not bind is refused with them, the conservative direction'
    }
}
