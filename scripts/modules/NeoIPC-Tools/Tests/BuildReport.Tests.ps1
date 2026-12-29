#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for the centralized build-report machinery.

.DESCRIPTION
    Covers Public/BuildReport.ps1: Write-NeoIPCBuildReport, New-NeoIPCBuildStep,
    Complete-NeoIPCBuildStep and Get-NeoIPCParameterSnapshot — the shared step/timing/parameter record
    every Build-*.ps1 wrapper emits alongside its rendered artifact.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/BuildReport.Tests.ps1
#>

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '..') -Force
    $script:StartedAt = '2026-07-01T00:00:00.0000000Z'
}

Describe 'Write-NeoIPCBuildReport' {
    It 'computes status: success when completed with no errors' {
        Write-NeoIPCBuildReport -Name 'X' -StartedAt $StartedAt -BuildCompleted $true 6>$null | Should -BeExactly 'success'
    }
    It 'computes status: failed when there are errors' {
        # The writer's reason is a non-terminating error by contract, so the call pins
        # the preference and observes the record whatever the test runner's session set
        # ErrorActionPreference to — the build-metadata step's pwsh shell sets Stop.
        Write-NeoIPCBuildReport -Name 'X' -StartedAt $StartedAt -BuildCompleted $true -Errors @('boom') -ErrorAction SilentlyContinue 6>$null | Should -BeExactly 'failed'
    }
    It 'computes status: cancelled when not completed and no errors' {
        Write-NeoIPCBuildReport -Name 'X' -StartedAt $StartedAt -BuildCompleted $false 6>$null | Should -BeExactly 'cancelled'
    }

    # The console of a quiet build carries warnings and errors only, so the status of a
    # failed build — the one thing only the writer knows before the builder exits 1 —
    # has to reach the caller on the error stream, where -Quiet cannot hide it.
    It 'sends the status of a failed build to the error stream' {
        $errorRecords = @()
        $null = Write-NeoIPCBuildReport -Name 'X' -StartedAt $StartedAt -BuildCompleted $true -Errors @('boom') `
            -ErrorAction SilentlyContinue -ErrorVariable errorRecords -WarningAction SilentlyContinue 3>$null 6>$null
        @($errorRecords | ForEach-Object { $_.Exception.Message }) | Should -Be @('Build status: failed')
    }
    It 'keeps a build that succeeds, and one that was cancelled, off the error stream' {
        $errorRecords = @()
        $null = Write-NeoIPCBuildReport -Name 'X' -StartedAt $StartedAt -BuildCompleted $true `
            -ErrorAction SilentlyContinue -ErrorVariable errorRecords -WarningAction SilentlyContinue 3>$null 6>$null
        @($errorRecords).Count | Should -Be 0
        $null = Write-NeoIPCBuildReport -Name 'X' -StartedAt $StartedAt -BuildCompleted $false `
            -ErrorAction SilentlyContinue -ErrorVariable errorRecords -WarningAction SilentlyContinue 3>$null 6>$null
        @($errorRecords).Count | Should -Be 0
    }
    # The builders call this writer under -InformationAction Ignore for -Quiet; the
    # summary lines below have to be the information stream's, so that call silences
    # them. Pinned against a future line that bypasses the stream, which Ignore could
    # not silence and a quiet build would leak.
    It 'writes no host line when it is called with -InformationAction Ignore' {
        $records = @(Write-NeoIPCBuildReport -Name 'X' -StartedAt $StartedAt -BuildCompleted $true `
            -InformationAction Ignore 6>&1)
        @($records | Where-Object { $_ -is [System.Management.Automation.InformationRecord] }).Count | Should -Be 0
    }

    Context 'JSON shape' {
        BeforeAll {
            $reportFilePath = Join-Path $TestDrive 'report.json'
            Write-NeoIPCBuildReport -Name 'Partner Report Build' -StartedAt $StartedAt `
                -OutputFilePaths @('b.pdf', 'a.pdf', 'a.pdf') -BuildCompleted $true -BuildReportFilePath $reportFilePath `
                -ScriptTimestamp '2026-07-01_000000Z' -OutputDirPath 'out' `
                -SiteCodes @('NEO_AT_X') -OutputLocales @('de') -OutputFormats @('pdf') `
                -ParameterHash 'abc' -Parameters ([ordered]@{ k = 1 }) `
                -BuildSteps @((New-NeoIPCBuildStep -SiteCode 'NEO_AT_X')) `
                -ExtraFields ([ordered]@{ patientId = 'P1' }) 6>$null | Out-Null
            $script:report = (Get-Content -LiteralPath $reportFilePath -Raw) | ConvertFrom-Json
            $script:keys = @($report.PSObject.Properties.Name)
        }
        It 'writes the JSON file' { Test-Path -LiteralPath (Join-Path $TestDrive 'report.json') | Should -BeTrue }
        It 'creates a parent directory missing on the way' {
            $nested = Join-Path $TestDrive 'not-yet\deeper\report.json'
            Write-NeoIPCBuildReport -Name 'Validation Report Build' -StartedAt $StartedAt -BuildCompleted $false -BuildReportFilePath $nested 6>$null | Out-Null
            Test-Path -LiteralPath $nested | Should -BeTrue -Because 'a build cancelled before its first output asked for the report, and no render created the directory'
            ((Get-Content -LiteralPath $nested -Raw) | ConvertFrom-Json).status | Should -BeExactly 'cancelled'
        }
        It 'resolves a relative destination against the caller''s location, as every cmdlet does' {
            $null = Push-Location -LiteralPath $TestDrive
            try {
                Write-NeoIPCBuildReport -Name 'Validation Report Build' -StartedAt $StartedAt -BuildCompleted $false -BuildReportFilePath 'caller\report.json' 6>$null | Out-Null
            }
            finally {
                Pop-Location
            }
            Test-Path -LiteralPath (Join-Path $TestDrive 'caller\report.json') | Should -BeTrue -Because 'the parent is created for the path the writer writes, not for .NET''s working directory'
        }
        It 'emits keys in the fixed order: envelope, common fields, extras, errors last' {
            $keys | Should -Be @('name', 'status', 'startedAt', 'completedAt', 'outputFilePaths',
                'scriptTimestamp', 'outputDirPath',
                'siteCodes', 'outputLocales', 'outputFormats', 'parameterHash', 'parameters',
                'buildSteps', 'patientId', 'errors')
        }
        It 'renames outputs -> outputFilePaths and dedups + sorts them' {
            $report.outputFilePaths | Should -Be @('a.pdf', 'b.pdf')
        }
        It 'carries the ExtraFields one-off through' { $report.patientId | Should -BeExactly 'P1' }
    }

    It 'omits common first-class fields that were not supplied' {
        $reportFilePath = Join-Path $TestDrive 'minimal.json'
        Write-NeoIPCBuildReport -Name 'Cert' -StartedAt $StartedAt -BuildCompleted $true -BuildReportFilePath $reportFilePath 6>$null | Out-Null
        $names = @(((Get-Content -LiteralPath $reportFilePath -Raw) | ConvertFrom-Json).PSObject.Properties.Name)
        $names | Should -Not -Contain 'siteCodes'
        $names | Should -Not -Contain 'buildSteps'
        $names | Should -Be @('name', 'status', 'startedAt', 'completedAt', 'outputFilePaths', 'errors')
    }

    It 'always serialises outputLocales/outputFormats as arrays even for a single value' {
        $reportFilePath = Join-Path $TestDrive 'single.json'
        Write-NeoIPCBuildReport -Name 'Val' -StartedAt $StartedAt -BuildCompleted $true -BuildReportFilePath $reportFilePath `
            -OutputLocales @('de') -OutputFormats @('pdf') 6>$null | Out-Null
        $json = Get-Content -LiteralPath $reportFilePath -Raw
        $json | Should -Match '"outputLocales":\s*\['
        $json | Should -Match '"outputFormats":\s*\['
    }
}

Describe 'New-NeoIPCBuildStep' {
    It 'produces the canonical camelCase step schema' {
        $step = New-NeoIPCBuildStep -SiteCode 'S' -OutputLocale 'de' -OutputFormat 'pdf' -OutputFileName 'f.pdf' -QmdFilePath 'r.qmd' -QmdParams @{ a = 1 }
        @($step.Keys) | Should -Be @('siteCode', 'outputLocale', 'outputFormat', 'stepStartedAt', 'outputFileName', 'qmdFilePath', 'qmdParams', 'messages', 'status', 'exitCode')
        $step.status | Should -BeExactly 'planned'
        $step.exitCode | Should -BeNullOrEmpty
        $step.messages | Should -BeNullOrEmpty
    }
    It 'leaves omitted fields as $null (not empty string)' {
        $step = New-NeoIPCBuildStep -OutputFormat 'json'
        $step.outputLocale | Should -BeExactly $null
        $step.siteCode | Should -BeExactly $null
        $step.qmdParams | Should -BeOfType [hashtable]
    }
}

Describe 'Complete-NeoIPCBuildStep' {
    It 'maps a Success result onto the step' {
        $step = New-NeoIPCBuildStep -SiteCode 'S' | Complete-NeoIPCBuildStep -Result ([pscustomobject]@{ Status = 'Success'; ExitCode = 0; Messages = @('ok') })
        $step.status | Should -BeExactly 'success'
        $step.exitCode | Should -Be 0
        $step.messages | Should -Be @('ok')
    }
    It 'maps an Error result onto the step' {
        $step = New-NeoIPCBuildStep | Complete-NeoIPCBuildStep -Result ([pscustomobject]@{ Status = 'Error'; ExitCode = 1; Messages = @('boom') })
        $step.status | Should -BeExactly 'error'
        $step.exitCode | Should -Be 1
    }
    It 'accepts explicit -Status / -Messages (for -WhatIf planned steps)' {
        $step = New-NeoIPCBuildStep | Complete-NeoIPCBuildStep -Status 'planned' -Messages @('WhatIf: would render')
        $step.status | Should -BeExactly 'planned'
        $step.messages | Should -Be @('WhatIf: would render')
    }
}

Describe 'Get-NeoIPCParameterSnapshot' {
    It 'excludes sensitive keys, sorts, and returns a 64-char sha256 hex hash' {
        $snap = Get-NeoIPCParameterSnapshot -BoundParameters ([ordered]@{ Token = 'secret'; Password = 'p'; SiteCodeFilter = 'NEO_.*'; IncludeTestData = $true })
        $snap.source.Contains('Token') | Should -BeFalse
        $snap.source.Contains('Password') | Should -BeFalse
        @($snap.source.Keys) | Should -Be @('IncludeTestData', 'SiteCodeFilter')
        $snap.hash | Should -Match '^[0-9a-f]{64}$'
    }
    It 'is deterministic for the same inputs' {
        $a = Get-NeoIPCParameterSnapshot -BoundParameters ([ordered]@{ SiteCodeFilter = 'NEO_.*' })
        $b = Get-NeoIPCParameterSnapshot -BoundParameters ([ordered]@{ SiteCodeFilter = 'NEO_.*' })
        $a.hash | Should -BeExactly $b.hash
    }
}

Describe 'Get-NeoIPCRenderLogLevel' {
    BeforeAll {
        $script:esc = [char]27
    }

    It 'classifies <Expected> for <Description>' -ForEach @(
        # The reports' own logger layout is "{level} [{namespace}] {msg}".
        @{ Description = 'a logger WARN record'; Line = 'WARN [partner-report] sparse'; Expected = 'Warning' }
        @{ Description = 'a logger ERROR record'; Line = 'ERROR [neoipcr] boom'; Expected = 'Error' }
        # Quarto's own diagnostics.
        @{ Description = 'a Quarto WARNING'; Line = 'WARNING: unresolved link'; Expected = 'Warning' }
        # Pandoc brackets its verbosity; Quarto forwards that stderr verbatim.
        @{ Description = 'a bracketed Pandoc warning'; Line = '[WARNING] Could not fetch resource'; Expected = 'Warning' }
        @{ Description = 'a bracketed Pandoc error'; Line = '[ERROR] Could not convert'; Expected = 'Error' }
        # LaTeX announces an error with a leading bang.
        @{ Description = 'a LaTeX error'; Line = '! Undefined control sequence'; Expected = 'Error' }
        @{ Description = 'a German R error'; Line = 'Fehler in eval(x): nicht gefunden'; Expected = 'Error' }
        # Not levels at all.
        @{ Description = 'an INFO record'; Line = 'INFO [neoipcr] 42 rows'; Expected = $null }
        @{ Description = 'a word merely starting with WARN'; Line = 'WARNINGS_ENABLED=1'; Expected = $null }
        @{ Description = 'an indented continuation line'; Line = '  [WARNING] continued'; Expected = $null }
        # ^ must bind to every alternative: a sticky error flag means one mid-line
        # "Fehler" would otherwise stamp the whole render as failed.
        @{ Description = 'Fehler in the middle of a line'; Line = 'Es trat kein Fehler auf'; Expected = $null }
    ) {
        Get-NeoIPCRenderLogLevel -Line $Line | Should -BeExactly $Expected
    }

    # Quarto wraps the WHOLE of knitr's stderr in red — colors.red(output) in
    # refs/quarto-cli/src/execute/rmd.ts — optionally after a reset, so every
    # warning and error the R engine raises during a render arrives coloured.
    # A classifier admitting only some colours drops all of them silently.
    It 'sees through any run of ANSI colour sequences' {
        Get-NeoIPCRenderLogLevel -Line "$esc[31mWARN [partner-report] sparse" | Should -BeExactly 'Warning'
        Get-NeoIPCRenderLogLevel -Line "$esc[39m$esc[31mWARN [partner-report] sparse" | Should -BeExactly 'Warning'
        Get-NeoIPCRenderLogLevel -Line "$esc[39m$esc[31mFehler in eval(x)" | Should -BeExactly 'Error'
        Get-NeoIPCRenderLogLevel -Line "$esc[39m[WARNING] Could not fetch" | Should -BeExactly 'Warning'
        Get-NeoIPCRenderLogLevel -Line "$esc[33mWARNING: yellow still works" | Should -BeExactly 'Warning'
    }

    It 'returns nothing for an empty line' {
        Get-NeoIPCRenderLogLevel -Line '' | Should -BeExactly $null
    }
}

Describe 'Test-NeoIPCRenderWarningHead' {
    BeforeAll {
        $script:esc = [char]27
    }

    # A Quarto filter warning names its source file and line in parentheses;
    # its message may follow on the same line or, when it begins with a
    # newline as the stray-fence diagnostic does, on lines of its own.
    It 'is true for a filter warning head, with or without text on it' {
        Test-NeoIPCRenderWarningHead -Line 'WARNING (C:/Program Files/Quarto/share/filters/main.lua:10090) ' | Should -BeTrue
        Test-NeoIPCRenderWarningHead -Line "$esc[33mWARNING (main.lua:10090) " | Should -BeTrue
        Test-NeoIPCRenderWarningHead -Line 'WARNING (main.lua:10090)' | Should -BeTrue
        Test-NeoIPCRenderWarningHead -Line 'WARNING (main.lua:14840) Unable to resolve crossref @sec-solution-6' | Should -BeTrue
    }

    It 'is true for the word on a failed validation of the PDF' {
        Test-NeoIPCRenderWarningHead -Line 'WARN: PDF validation failed for a-4:' | Should -BeTrue
        Test-NeoIPCRenderWarningHead -Line "$esc[33mWARN: PDF validation failed for ua-2:" | Should -BeTrue
    }

    It 'is false for a warning of one line' {
        Test-NeoIPCRenderWarningHead -Line 'WARNING: unresolved link' | Should -BeFalse
        Test-NeoIPCRenderWarningHead -Line '[WARNING] Could not fetch resource' | Should -BeFalse
        Test-NeoIPCRenderWarningHead -Line 'WARN [partner-report] sparse' | Should -BeFalse
        # Parentheses that do not hold a Lua source location.
        Test-NeoIPCRenderWarningHead -Line 'WARNING (HTTP status:404) resource not found' | Should -BeFalse
        Test-NeoIPCRenderWarningHead -Line 'WARNING (see below) ' | Should -BeFalse
        Test-NeoIPCRenderWarningHead -Line '' | Should -BeFalse
    }
}

Describe 'Test-NeoIPCRenderAnnouncement' {
    It 'names the loader line as expected' -TestCases @(
        @{ Line = 'Loading neoipcr from source: /neoipcr'; Expected = $true }
        @{ Line = 'Loading neoipcr 1.4.0 from /usr/lib/R/site-library'; Expected = $true }
        @{ Line = 'WARN [partner-report] Loading neoipcr failed'; Expected = $false }
        @{ Line = 'Loading tidyverse quietly'; Expected = $false }
        @{ Line = 'INFO [reference-report] Calculating dataset 3 of 10: 1000-1499-g'; Expected = $true }
        @{ Line = 'INFO [reference-report] Reference data written to: a.json'; Expected = $false }
        @{ Line = ''; Expected = $false }
    ) {
        Test-NeoIPCRenderAnnouncement -Line $Line | Should -Be $Expected
    }

    # A case of its own, since Pester writes a case's values into its XML report, where the escape
    # character is not allowed.
    It 'names the loader line behind a colour sequence' {
        Test-NeoIPCRenderAnnouncement -Line "$([char]27)[31mLoading neoipcr from source: C:\src\neoipcr" | Should -BeTrue
    }
}

Describe 'Test-NeoIPCRecordNotesAnnouncement' {
    # The Patient Data Report announces a note-bearing record as one WARN
    # line — the child's own console line and the echo the wrapper reads
    # back stand in the same shape — and Build-PatientDataReport.ps1 reads
    # that line from the child's captured messages to print its own
    # advisory and to record the count in the build report. The patient's
    # record, not some other report's, is what the advisory warns about, so
    # the line is recognized under the report's own namespace only; the
    # sentence itself is pinned in the report's tests, where it is emitted.
    # A warning, not an information line: `-Quiet` keeps warnings. A record
    # holding zero notes is not a note-bearing record, and the announcement
    # of one must never reach this classifier; were it to, the count in the
    # build report could not be trusted either.
    It 'names the announcement as expected' -TestCases @(
        @{ Line = 'WARN [patient-data-report] The record holds 2 free-text note(s).'; Expected = $true }
        @{ Line = 'WARN [patient-data-report] The record holds 1 free-text note(s).'; Expected = $true }
        @{ Line = 'WARN [patient-data-report] The record holds 10 free-text note(s).'; Expected = $true }
        @{ Line = 'WARN [patient-data-report] The record holds 0 free-text note(s).'; Expected = $false }
        @{ Line = 'WARN [patient-data-report] The record holds 01 free-text note(s).'; Expected = $false }
        @{ Line = 'INFO [patient-data-report] The record holds 2 free-text note(s).'; Expected = $false }
        @{ Line = 'WARN [reference-report] The record holds 2 free-text note(s).'; Expected = $false }
        @{ Line = 'The record holds 2 free-text note(s).'; Expected = $false }
        @{ Line = 'WARN [patient-data-report] Notes reviewed and cleared'; Expected = $false }
        @{ Line = ''; Expected = $false }
    ) {
        Test-NeoIPCRecordNotesAnnouncement -Line $Line | Should -Be $Expected
    }

    # Quarto colours the render's whole stderr, the announcement included.
    It 'names the announcement behind a colour sequence' {
        Test-NeoIPCRecordNotesAnnouncement -Line "$([char]27)[33mWARN [patient-data-report] The record holds 2 free-text note(s)." | Should -BeTrue
    }

    # A help block in the wrong shape is lost silently, leaving Get-Help a
    # synthesized syntax line, so the parser's own view of the function is
    # what the test reads.
    It 'keeps its help where the parser finds it' {
        $file = Join-Path $PSScriptRoot '..' 'Public' 'ReportHelpers.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null)
        $function = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Test-NeoIPCRecordNotesAnnouncement' }, $true)
        $function.GetHelpContent() | Should -Not -BeNullOrEmpty
    }
}

Describe 'Build-PatientDataReport.ps1, run with its import, authentication, and child build mocked, advises on a record that holds notes' {
    BeforeAll {
        $script:PatientDataReportScript = Join-Path $PSScriptRoot '..' '..' '..' 'Build-PatientDataReport.ps1'
        # A note is staff free text and can name other people, whose rights
        # limit what the copy may contain; whoever hands the copy out has to
        # read the notes first (Article 15, paragraph 4). The script writes
        # this one warning when the build reported notes — a warning, not an
        # information line, because `-Quiet` keeps warnings and whoever
        # hands the copy out must learn of the notes.
        $script:NotesAdvisory = 'This record holds notes. Read every note before handing out a copy: notes are free text and can name other people, whose rights limit what the copy may contain (Article 15, paragraph 4).'
        # Global stubs let the child commands resolve wherever the tests run
        # and shadow the real executables, so no case can run the real
        # toolchain by accident; each case mocks the behaviour.
        function global:quarto { param([Parameter(ValueFromRemainingArguments)] $Arguments) }
        function global:Rscript { param([Parameter(ValueFromRemainingArguments)] $Arguments) }
    }
    AfterAll {
        Remove-Item -Path 'Function:\quarto', 'Function:\Rscript' -ErrorAction SilentlyContinue
    }
    BeforeEach {
        Mock Import-Module { }
        Mock Resolve-NeoIPCAuth { @{ AuthType = 'None' } }
    }

    It 'advises after a render of a record that holds notes' {
        Mock Invoke-QuartoRender {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('Loading neoipcr from source: /src/neoipcr',
                             'WARN [patient-data-report] The record holds 2 free-text note(s).',
                             'Output created: report.pdf')
            }
        }
        $global:LASTEXITCODE = 0
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' `
            -OutputDir (Join-Path $TestDrive 'out-notes') -WarningVariable noteWarnings 3>$null 6>$null
        @($noteWarnings | ForEach-Object { "$_" }) | Should -Contain $script:NotesAdvisory
    }

    It 'advises after a JSON build whose data step reports notes' {
        Mock Invoke-Rscript {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('Loading neoipcr from source: /src/neoipcr',
                             'WARN [patient-data-report] The record holds 1 free-text note(s).')
                ErrorLines = @()
            }
        }
        $global:LASTEXITCODE = 0
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' -OutputFormat json `
            -OutputDir (Join-Path $TestDrive 'out-notes-json') -WarningVariable noteWarnings 3>$null 6>$null
        @($noteWarnings | ForEach-Object { "$_" }) | Should -Contain $script:NotesAdvisory
    }

    # Whoever hands the copy out must learn of the notes wherever the build
    # runs: the warning keeps the advisory where `-Quiet` silences the rest,
    # where the child wrote its own lines to a log file (the child echoes
    # the same line to the message stream then, which this captured
    # message stands for), and never as a plain information line.
    It 'keeps the advisory under -Quiet' {
        Mock Invoke-QuartoRender {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('WARN [patient-data-report] The record holds 2 free-text note(s).')
            }
        }
        $global:LASTEXITCODE = 0
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' -Quiet `
            -OutputDir (Join-Path $TestDrive 'out-quiet') -WarningVariable noteWarnings 3>$null 6>$null
        @($noteWarnings | ForEach-Object { "$_" }) | Should -Contain $script:NotesAdvisory
    }

    # Quarto drops the engine's own messages when a render succeeds under
    # `--quiet`; the advisory rides on those messages, so this wrapper's
    # render must not be handed the flag even under `-Quiet`. The R child
    # keeps its quiet flag, and `-Quiet` stays warnings-only.
    It 'does not hand --quiet to the Quarto child under -Quiet' {
        Mock Invoke-QuartoRender {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('Output created: report.pdf')
            }
        }
        $global:LASTEXITCODE = 0
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' -Quiet `
            -OutputDir (Join-Path $TestDrive 'out-quiet-args') -WarningAction SilentlyContinue 3>$null 6>$null
        Should -Invoke Invoke-QuartoRender -Times 1 -Exactly
        Should -Invoke Invoke-QuartoRender -Times 1 -Exactly -ParameterFilter {
            -not ($Arguments -contains '--quiet')
        }
    }

    It 'still runs the R child with its quiet flag under -Quiet' {
        Mock Invoke-Rscript {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('written: report.json')
                ErrorLines = @()
            }
        }
        $global:LASTEXITCODE = 0
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' `
            -OutputFormat json -Quiet `
            -OutputDir (Join-Path $TestDrive 'out-quiet-json') -WarningAction SilentlyContinue 3>$null 6>$null
        Should -Invoke Invoke-Rscript -Times 1 -Exactly -ParameterFilter {
            $Arguments -contains '--quiet'
        }
    }

    It 'writes the number of notes into the build report' {
        Mock Invoke-QuartoRender {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('WARN [patient-data-report] The record holds 2 free-text note(s).',
                             'Output created: report.pdf')
            }
        }
        $global:LASTEXITCODE = 0
        $outDir = Join-Path $TestDrive 'out-count'
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' `
            -OutputDir $outDir -JsonReport -WarningAction SilentlyContinue 3>$null 6>$null
        $reportFile = Get-ChildItem -LiteralPath $outDir -Filter '*_NeoIPC-Surveillance-Patient-Data-Report-Build.json' |
            Select-Object -First 1
        $null -ne $reportFile | Should -BeTrue -Because 'the -JsonReport switch writes the build report into the output directory'
        $report = (Get-Content -LiteralPath $reportFile.FullName -Raw) | ConvertFrom-Json
        $report.recordNotes | Should -Be 2
    }

    It 'keeps the number of notes in the build report when the caller stops at the warning' {
        Mock Invoke-QuartoRender {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('WARN [patient-data-report] The record holds 2 free-text note(s).',
                             'Output created: report.pdf')
            }
        }
        $global:LASTEXITCODE = 0
        # A caller may hold warnings to a terminating error; that is the
        # caller's right in PowerShell and does not undo the finished build,
        # so the count read back from the child's line still belongs in the
        # report the finally block writes.
        $outDir = Join-Path $TestDrive 'out-count-warning-stop'
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' `
            -OutputDir $outDir -JsonReport -WarningAction Stop 3>$null 6>$null
        $reportFile = Get-ChildItem -LiteralPath $outDir -Filter '*_NeoIPC-Surveillance-Patient-Data-Report-Build.json' |
            Select-Object -First 1
        $null -ne $reportFile | Should -BeTrue -Because 'the finally block writes the build report even where the warning ended the try block'
        $report = (Get-Content -LiteralPath $reportFile.FullName -Raw) | ConvertFrom-Json
        $report.recordNotes | Should -Be 2
    }

    It 'advises nothing for a record without notes' {
        Mock Invoke-QuartoRender {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('Loading neoipcr from source: /src/neoipcr',
                             'Output created: report.pdf')
            }
        }
        $global:LASTEXITCODE = 0
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' `
            -OutputDir (Join-Path $TestDrive 'out-clean') -WarningVariable noteWarnings 3>$null 6>$null
        @($noteWarnings).Count | Should -Be 0
    }
}

Describe 'Test-NeoIPCUnrenderableTextAnnouncement' {
    # The Patient Data Report weighs its free texts against the scripts its
    # PDF fonts cover and announces the count of those the PDF shows as
    # empty boxes — Hebrew, Arabic, Chinese, Japanese, emoji — under its
    # own namespace, for a PDF render alone. Build-PatientDataReport.ps1
    # reads that line from the child's captured messages to print its own
    # advisory and to record the count in the build report; the sentence
    # itself is pinned in the report's tests, where it is emitted. A count
    # of zero is announced nowhere, and a line saying zero must not reach
    # this classifier.
    It 'names the announcement as expected' -TestCases @(
        @{ Line = 'WARN [patient-data-report] The record holds free text in 2 place(s) that the PDF cannot show; the HTML copy shows it whole.'; Expected = $true }
        @{ Line = 'WARN [patient-data-report] The record holds free text in 1 place(s) that the PDF cannot show; the HTML copy shows it whole.'; Expected = $true }
        @{ Line = 'WARN [patient-data-report] The record holds free text in 10 place(s) that the PDF cannot show; the HTML copy shows it whole.'; Expected = $true }
        @{ Line = 'WARN [patient-data-report] The record holds free text in 0 place(s) that the PDF cannot show; the HTML copy shows it whole.'; Expected = $false }
        @{ Line = 'WARN [patient-data-report] The record holds free text in 01 place(s) that the PDF cannot show; the HTML copy shows it whole.'; Expected = $false }
        @{ Line = 'INFO [patient-data-report] The record holds free text in 2 place(s) that the PDF cannot show; the HTML copy shows it whole.'; Expected = $false }
        @{ Line = 'WARN [reference-report] The record holds free text in 2 place(s) that the PDF cannot show; the HTML copy shows it whole.'; Expected = $false }
        @{ Line = 'The record holds free text in 2 place(s) that the PDF cannot show; the HTML copy shows it whole.'; Expected = $false }
        @{ Line = 'WARN [patient-data-report] The record holds 2 free-text note(s).'; Expected = $false }
        @{ Line = ''; Expected = $false }
    ) {
        Test-NeoIPCUnrenderableTextAnnouncement -Line $Line | Should -Be $Expected
    }

    # Quarto colours the render's whole stderr, the announcement included.
    It 'names the announcement behind a colour sequence' {
        Test-NeoIPCUnrenderableTextAnnouncement -Line "$([char]27)[33mWARN [patient-data-report] The record holds free text in 1 place(s) that the PDF cannot show; the HTML copy shows it whole." | Should -BeTrue
    }

    It 'keeps its help where the parser finds it' {
        $file = Join-Path $PSScriptRoot '..' 'Public' 'ReportHelpers.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null)
        $function = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Test-NeoIPCUnrenderableTextAnnouncement' }, $true)
        $function.GetHelpContent() | Should -Not -BeNullOrEmpty
    }
}

Describe 'Build-PatientDataReport.ps1, run with its import, authentication, and child build mocked, advises on a record whose PDF cannot show some free text' {
    BeforeAll {
        $script:PatientDataReportScript = Join-Path $PSScriptRoot '..' '..' '..' 'Build-PatientDataReport.ps1'
        # Free text outside the scripts the PDF's fonts cover stands in the
        # PDF as empty boxes, which the file's reader learns of nowhere else;
        # the HTML copy shows it whole, so whoever hands the copy out has to
        # give that copy with the PDF. A warning, not an information line,
        # because `-Quiet` keeps warnings.
        $script:TextAdvisory = 'This record holds free text the PDF cannot show. Hand out the HTML copy with it: the HTML copy shows that text whole.'
        function global:quarto { param([Parameter(ValueFromRemainingArguments)] $Arguments) }
        function global:Rscript { param([Parameter(ValueFromRemainingArguments)] $Arguments) }
    }
    AfterAll {
        Remove-Item -Path 'Function:\quarto', 'Function:\Rscript' -ErrorAction SilentlyContinue
    }
    BeforeEach {
        Mock Import-Module { }
        Mock Resolve-NeoIPCAuth { @{ AuthType = 'None' } }
    }

    It 'advises after a render whose record holds text the PDF cannot show' {
        Mock Invoke-QuartoRender {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('WARN [patient-data-report] The record holds 2 free-text note(s).',
                             'WARN [patient-data-report] The record holds free text in 2 place(s) that the PDF cannot show; the HTML copy shows it whole.',
                             'Output created: report.pdf')
            }
        }
        $global:LASTEXITCODE = 0
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' `
            -OutputDir (Join-Path $TestDrive 'out-unrenderable') -WarningVariable textWarnings 3>$null 6>$null
        @($textWarnings | ForEach-Object { "$_" }) | Should -Contain $script:TextAdvisory
    }

    It 'keeps the advisory under -Quiet' {
        Mock Invoke-QuartoRender {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('WARN [patient-data-report] The record holds free text in 1 place(s) that the PDF cannot show; the HTML copy shows it whole.')
            }
        }
        $global:LASTEXITCODE = 0
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' -Quiet `
            -OutputDir (Join-Path $TestDrive 'out-unrenderable-quiet') -WarningVariable textWarnings 3>$null 6>$null
        @($textWarnings | ForEach-Object { "$_" }) | Should -Contain $script:TextAdvisory
    }

    It 'writes the number of unrenderable texts into the build report' {
        Mock Invoke-QuartoRender {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('WARN [patient-data-report] The record holds free text in 3 place(s) that the PDF cannot show; the HTML copy shows it whole.',
                             'Output created: report.pdf')
            }
        }
        $global:LASTEXITCODE = 0
        $outDir = Join-Path $TestDrive 'out-unrenderable-count'
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' `
            -OutputDir $outDir -JsonReport -WarningAction SilentlyContinue 3>$null 6>$null
        $reportFile = Get-ChildItem -LiteralPath $outDir -Filter '*_NeoIPC-Surveillance-Patient-Data-Report-Build.json' |
            Select-Object -First 1
        $null -ne $reportFile | Should -BeTrue -Because 'the -JsonReport switch writes the build report into the output directory'
        $report = (Get-Content -LiteralPath $reportFile.FullName -Raw) | ConvertFrom-Json
        $report.unrenderableTexts | Should -Be 3
    }

    It 'keeps the number in the build report when the caller stops at the warning' {
        Mock Invoke-QuartoRender {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('WARN [patient-data-report] The record holds free text in 2 place(s) that the PDF cannot show; the HTML copy shows it whole.',
                             'Output created: report.pdf')
            }
        }
        $global:LASTEXITCODE = 0
        # The count stands before the warning in the script, as with the
        # notes: a caller who stops at the warning still gets the report.
        $outDir = Join-Path $TestDrive 'out-unrenderable-warning-stop'
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' `
            -OutputDir $outDir -JsonReport -WarningAction Stop 3>$null 6>$null
        $reportFile = Get-ChildItem -LiteralPath $outDir -Filter '*_NeoIPC-Surveillance-Patient-Data-Report-Build.json' |
            Select-Object -First 1
        $null -ne $reportFile | Should -BeTrue -Because 'the finally block writes the build report even where the warning ended the try block'
        $report = (Get-Content -LiteralPath $reportFile.FullName -Raw) | ConvertFrom-Json
        $report.unrenderableTexts | Should -Be 2
    }

    It 'keeps both numbers when the record holds notes and unrenderable text and the caller stops' {
        Mock Invoke-QuartoRender {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('WARN [patient-data-report] The record holds 12 free-text note(s).',
                             'WARN [patient-data-report] The record holds free text in 2 place(s) that the PDF cannot show; the HTML copy shows it whole.',
                             'Output created: report.pdf')
            }
        }
        $global:LASTEXITCODE = 0
        # Both counts have to be read before either warning: the caller who
        # stops at the notes warning still relies on the report for what the
        # warnings could no longer tell them.
        $outDir = Join-Path $TestDrive 'out-both-warning-stop'
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' `
            -OutputDir $outDir -JsonReport -WarningAction Stop 3>$null 6>$null
        $reportFile = Get-ChildItem -LiteralPath $outDir -Filter '*_NeoIPC-Surveillance-Patient-Data-Report-Build.json' |
            Select-Object -First 1
        $null -ne $reportFile | Should -BeTrue -Because 'the finally block writes the build report even where the first warning ended the try block'
        $report = (Get-Content -LiteralPath $reportFile.FullName -Raw) | ConvertFrom-Json
        $report.recordNotes | Should -Be 12
        $report.unrenderableTexts | Should -Be 2 -Because 'the second count is read before the first warning, not after it'
    }

    It 'advises nothing for a record the fonts cover' {
        Mock Invoke-QuartoRender {
            [pscustomobject]@{
                Status = 'Success'; ExitCode = 0
                Messages = @('Loading neoipcr from source: /src/neoipcr',
                             'Output created: report.pdf')
            }
        }
        $global:LASTEXITCODE = 0
        $null = & $script:PatientDataReportScript 'P-001' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' `
            -OutputDir (Join-Path $TestDrive 'out-unrenderable-clean') -WarningVariable textWarnings 3>$null 6>$null
        @($textWarnings).Count | Should -Be 0
    }
}

Describe 'Invoke-QuartoRender' {
    BeforeAll {
        # The helper runs the `quarto` executable. A global stub stands in for it
        # so the command resolves wherever the tests run; each case then mocks its
        # behaviour in the module's scope.
        function global:quarto { param([Parameter(ValueFromRemainingArguments)] $Arguments) }
    }
    AfterAll {
        Remove-Item -Path 'Function:\quarto' -ErrorAction SilentlyContinue
    }

    # A render that finds nothing to report is an ordinary successful render:
    # nothing in the output may turn it into anything else, or the per-site
    # wrappers would drop the clean sites' files.
    It 'reports Success for a render that exits 0 without an error line' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            'processing file: Validation-Report.qmd'
            'No problem detected'
            'Output created: report.pdf'
        }
        $result = Invoke-QuartoRender -Arguments @('render', 'r.qmd') 6>$null
        $result.Status | Should -BeExactly 'Success'
        $result.ExitCode | Should -Be 0
        $result.Messages | Should -Contain 'Output created: report.pdf'
    }
    # The wrappers' -Quiet quiets the children and keeps warnings: the line a
    # render warns with must survive exactly that setting, or a record the copy
    # warns about is read in silence.
    It 'keeps a warning line of the render as a warning under the -Quiet settings' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            'WARNING: unresolved asset foo.png'
            'Output created: report.pdf'
        }
        $warnings = @()
        $result = Invoke-QuartoRender -Arguments @('render', 'r.qmd') `
            -WarningVariable warnings -InformationAction Ignore 6>$null
        $result.Status | Should -BeExactly 'Success'
        @($warnings | ForEach-Object { "$_" }) | Should -Contain 'WARNING: unresolved asset foo.png'
    }
    # The loader names the neoipcr it loaded on stderr, with no level word; the build log
    # must show that one line at the verbosity people actually run, where the other
    # unclassified lines stay on Write-Verbose.
    It 'shows the loader announcement at normal verbosity' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            'Loading neoipcr from source: /src/neoipcr'
            'Output created: report.html'
        }
        $records = @(Invoke-QuartoRender -Arguments @('render', 'r.qmd') 6>&1)
        @($records | Where-Object { $_ -is [System.Management.Automation.InformationRecord] } |
            ForEach-Object { "$_" }) | Should -Contain 'Loading neoipcr from source: /src/neoipcr'
    }
    # A build's own -Verbose reaches no function of a module, but the level that it hands its
    # children does.
    It 'shows every line at the level <Level>: <Shown>' -ForEach @(
        @{ Level = 'verbose'; Shown = $true }
        @{ Level = 'debug'; Shown = $true }
        @{ Level = 'normal'; Shown = $false }
    ) {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            'processing file: r.qmd'
        }
        $saved = $env:NEOIPC_LOG_LEVEL
        try {
            $env:NEOIPC_LOG_LEVEL = $Level
            $lines = @(Invoke-QuartoRender -Arguments @('render', 'r.qmd') 4>&1 5>$null 6>$null |
                Where-Object { $_ -is [System.Management.Automation.VerboseRecord] } | ForEach-Object { "$_" })
        } finally {
            if ($null -eq $saved) { [Environment]::SetEnvironmentVariable('NEOIPC_LOG_LEVEL', [NullString]::Value, 'Process') }
            else { $env:NEOIPC_LOG_LEVEL = $saved }
        }
        $lines -contains 'processing file: r.qmd' | Should -Be $Shown
    }

    It 'reports Error for a non-zero exit code' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 1
            'Quitting from lines 3-9'
        }
        $result = Invoke-QuartoRender -Arguments @('render', 'r.qmd') -ErrorAction SilentlyContinue 6>$null
        $result.Status | Should -BeExactly 'Error'
        $result.ExitCode | Should -Be 1
    }
    It 'reports Error for an error line even when the exit code is 0' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            'ERROR [validation-report] the import failed'
        }
        $result = Invoke-QuartoRender -Arguments @('render', 'r.qmd') -ErrorAction SilentlyContinue 6>$null
        $result.Status | Should -BeExactly 'Error'
    }

    # Quarto's normalize filter puts its stray-fence message on the lines after
    # the WARNING head. The whole message must reach the warning stream, the
    # blank line that ends it must end the forwarding, and the ordinary output
    # after it must not be reported as a warning.
    It 'forwards the body of a warning whose head carries no message, up to the blank line' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            'processing file: Validation-Report.qmd'
            'WARNING (C:/Program Files/Quarto/share/filters/main.lua:10090) '
            'The following string was found in the document: :::'
            'This usually indicates a problem with a fenced div in the document.'
            ''
            'Output created: report.pdf'
        }
        $result = Invoke-QuartoRender -Arguments @('render', 'r.qmd') -WarningVariable warnings 6>$null 3>$null
        $result.Status | Should -BeExactly 'Success'
        $texts = @($warnings | ForEach-Object { $_.Message })
        $texts | Should -Contain 'WARNING (C:/Program Files/Quarto/share/filters/main.lua:10090) '
        $texts | Should -Contain 'The following string was found in the document: :::'
        $texts | Should -Contain 'This usually indicates a problem with a fenced div in the document.'
        $texts | Should -Not -Contain 'Output created: report.pdf'
        $texts | Should -Not -Contain 'processing file: Validation-Report.qmd'
        $texts.Count | Should -Be 3
    }

    It 'keeps a body line that itself reads as a warning inside the body' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            'WARNING (main.lua:10090) '
            'WARNING: the document holds a stray fence'
            'Please check the document for errors.'
            ''
            'Output created: report.pdf'
        }
        $null = Invoke-QuartoRender -Arguments @('render', 'r.qmd') -WarningVariable warnings 6>$null 3>$null
        @($warnings | ForEach-Object { $_.Message }) | Should -Be @(
            'WARNING (main.lua:10090) ',
            'WARNING: the document holds a stray fence',
            'Please check the document for errors.')
    }

    It 'keeps a body line that itself reads as an error inside the body, and the render successful' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            'WARNING (main.lua:10090) '
            'ERROR: this sentence belongs to the warning'
            ''
            'ERROR [validation-report] a real error after the body'
        }
        $result = Invoke-QuartoRender -Arguments @('render', 'r.qmd') -ErrorAction SilentlyContinue -WarningVariable warnings 6>$null 3>$null
        @($warnings | ForEach-Object { $_.Message }) | Should -Be @(
            'WARNING (main.lua:10090) ',
            'ERROR: this sentence belongs to the warning')
        # The blank line ends the body, so an error after it is still one.
        $result.Status | Should -BeExactly 'Error'
    }

    # Quarto colours a filter warning as a whole, so the reset lands on a line
    # of its own after the message and is the blank line that ends it.
    It 'ends a one-line filter warning at the colour reset that follows it' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            "$([char]27)[33mWARNING (main.lua:14840) Unable to resolve crossref @sec-solution-6"
            "$([char]27)[39m"
            'Output created: report.pdf'
        }
        $null = Invoke-QuartoRender -Arguments @('render', 'r.qmd') -WarningVariable warnings 6>$null 3>$null
        @($warnings | ForEach-Object { $_.Message }) | Should -Be @("$([char]27)[33mWARNING (main.lua:14840) Unable to resolve crossref @sec-solution-6")
    }

    It 'forwards the continuation of a filter warning whose head carries text' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            'WARNING (main.lua:20000) The first line of the message'
            'and its second line.'
            ''
            'Output created: report.pdf'
        }
        $null = Invoke-QuartoRender -Arguments @('render', 'r.qmd') -WarningVariable warnings 6>$null 3>$null
        @($warnings | ForEach-Object { $_.Message }) | Should -Be @(
            'WARNING (main.lua:20000) The first line of the message',
            'and its second line.')
    }

    # Quarto's lines as a render prints them: no blank one stands before the line
    # on the finished file, whose name is no part of what the PDF breaks.
    It 'forwards the rules that a PDF breaks, and not the line on the finished file' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            '[verapdf]: Validating t.pdf against PDF/4...FAILED'
            ''
            'WARN: PDF validation failed for a-4:'
            'Error 6.1.3: the file has no trailer ID'
            'See verapdf output for details'
            'Output created: t.pdf'
            'WARN: a warning of its own'
        }
        $result = Invoke-QuartoRender -Arguments @('render', 'r.qmd') -WarningVariable warnings 6>$null 3>$null
        $result.Status | Should -BeExactly 'Success'
        @($warnings | ForEach-Object { $_.Message }) | Should -Be @(
            'WARN: PDF validation failed for a-4:',
            'Error 6.1.3: the file has no trailer ID',
            'See verapdf output for details',
            'WARN: a warning of its own')
    }

    # Pandoc's own warnings and the reports' logger records are single lines
    # with nothing after them to absorb.
    It 'forwards a non-filter warning alone' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            '[WARNING] Could not fetch resource'
            'Output created: report.pdf'
        }
        $null = Invoke-QuartoRender -Arguments @('render', 'r.qmd') -WarningVariable warnings 6>$null 3>$null
        @($warnings | ForEach-Object { $_.Message }) | Should -Be @('[WARNING] Could not fetch resource')
    }

    # A failed render's reason has to reach the caller, not just the host: the host is
    # the one thing a quiet build silences, and a build that fails has to say why even
    # then. The error stream is the stream that survives.
    It 'sends the failed child''s error lines to the error stream' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 1
            'ERROR [validation-report] the import failed'
            'Quitting from lines 3-9'
        }
        $errorRecords = @()
        $records = @(Invoke-QuartoRender -Arguments @('render', 'r.qmd') -ErrorAction SilentlyContinue -ErrorVariable errorRecords 6>&1)
        @($errorRecords | ForEach-Object { $_.Exception.Message }) | Should -Contain 'ERROR [validation-report] the import failed'
        @($records | ForEach-Object { "$_" }) | Should -Not -Contain 'ERROR [validation-report] the import failed'
    }

    It 'sends the safety net, the word on a failure it could not classify, to the error stream too' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 1
            'quarto stopped without an error line'
        }
        $errorRecords = @()
        $null = Invoke-QuartoRender -Arguments @('render', 'r.qmd') -ErrorAction SilentlyContinue -ErrorVariable errorRecords 6>$null
        @($errorRecords | ForEach-Object { $_.Exception.Message } | Where-Object { $_ -like '*no recognised error line was captured*' }).Count |
            Should -Be 1
    }

    # The success case pins what stays: the reason of a failure may move to the error
    # stream, but the finished render keeps its console word for callers without -Quiet.
    It 'says done on the host, and nothing on the error stream, for a render that succeeds' {
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            'Output created: report.pdf'
        }
        $errorRecords = @()
        $records = @(Invoke-QuartoRender -Arguments @('render', 'r.qmd') -ErrorAction SilentlyContinue -ErrorVariable errorRecords 6>&1)
        @($errorRecords).Count | Should -Be 0
        @($records | Where-Object { $_ -is [System.Management.Automation.InformationRecord] } |
                ForEach-Object { "$_" }) | Should -Contain 'done.'
    }
}

Describe 'Invoke-Rscript' {
    BeforeAll {
        # The helper runs the Rscript executable. A global stub stands in for it so the
        # command resolves wherever the tests run; each case then mocks its behaviour in
        # the module's scope, as Invoke-QuartoRender's cases do for quarto.
        function global:Rscript { param([Parameter(ValueFromRemainingArguments)] $Arguments) }
    }
    AfterAll {
        Remove-Item -Path 'Function:\Rscript' -ErrorAction SilentlyContinue
    }

    It 'sends the failed child''s error lines to the error stream' {
        Mock -ModuleName NeoIPC-Tools -CommandName Rscript -MockWith {
            $global:LASTEXITCODE = 1
            "Error: cannot open file 'a.R'"
        }
        $errorRecords = @()
        $null = Invoke-Rscript -Arguments @('a.R') -ErrorAction SilentlyContinue -ErrorVariable errorRecords 6>$null
        @($errorRecords | ForEach-Object { $_.Exception.Message }) | Should -Contain "Error: cannot open file 'a.R'"
    }

    It 'sends the safety net, the word on a failure it could not classify, to the error stream too' {
        Mock -ModuleName NeoIPC-Tools -CommandName Rscript -MockWith {
            $global:LASTEXITCODE = 1
            'Rscript stopped without an error line'
        }
        $errorRecords = @()
        $null = Invoke-Rscript -Arguments @('a.R') -ErrorAction SilentlyContinue -ErrorVariable errorRecords 6>$null
        @($errorRecords | ForEach-Object { $_.Exception.Message } | Where-Object { $_ -like '*no recognised error line was captured*' }).Count |
            Should -Be 1
    }

    It 'shows every line at the level <Level>: <Shown>' -ForEach @(
        @{ Level = 'verbose'; Shown = $true }
        @{ Level = 'debug'; Shown = $true }
        @{ Level = 'normal'; Shown = $false }
    ) {
        Mock -ModuleName NeoIPC-Tools -CommandName Rscript -MockWith {
            $global:LASTEXITCODE = 0
            'reading a file'
        }
        $saved = $env:NEOIPC_LOG_LEVEL
        try {
            $env:NEOIPC_LOG_LEVEL = $Level
            $lines = @(Invoke-Rscript -Arguments @('a.R') 4>&1 5>$null 6>$null |
                Where-Object { $_ -is [System.Management.Automation.VerboseRecord] } | ForEach-Object { "$_" })
        } finally {
            if ($null -eq $saved) { [Environment]::SetEnvironmentVariable('NEOIPC_LOG_LEVEL', [NullString]::Value, 'Process') }
            else { $env:NEOIPC_LOG_LEVEL = $saved }
        }
        $lines -contains 'reading a file' | Should -Be $Shown
    }

    It 'writes no host line for a run that succeeds' {
        Mock -ModuleName NeoIPC-Tools -CommandName Rscript -MockWith {
            $global:LASTEXITCODE = 0
            'reading data'
        }
        $records = @(Invoke-Rscript -Arguments @('a.R') 6>&1)
        @($records | Where-Object { $_ -is [System.Management.Automation.InformationRecord] }).Count | Should -Be 0
    }

    # The loader names the neoipcr it loaded on stderr, with no level word; a generator run
    # through this function must show that one line at the verbosity people actually run,
    # where the other unclassified lines stay on Write-Verbose. Red without the announcement
    # branch in the loop.
    It 'shows the loader announcement at normal verbosity' {
        Mock -ModuleName NeoIPC-Tools -CommandName Rscript -MockWith {
            $global:LASTEXITCODE = 0
            'Loading neoipcr 1.4.0 from C:/lib'
            'writing output'
        }
        $records = @(Invoke-Rscript -Arguments @('a.R') 6>&1)
        @($records | Where-Object { $_ -is [System.Management.Automation.InformationRecord] } |
            ForEach-Object { "$_" }) | Should -Contain 'Loading neoipcr 1.4.0 from C:/lib'
    }
}

Describe 'The level of the lines that <_> asks its children for' -ForEach @(
    'Build-PartnerReport.ps1', 'Build-ReferenceReport.ps1', 'Build-ValidationReport.ps1'
    'Build-PatientDataReport.ps1', 'Build-PartnerCertificate.ps1'
) {
    BeforeAll {
        # The build's own statements, run under its own switches and without the build around them.
        $path = Join-Path $PSScriptRoot '..' '..' '..' $_
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path -LiteralPath $path).Path, [ref]$null, [ref]$null)
        $names = '$debugRequested', '$verboseRequested', '$logLevel'
        $statements = @($ast.EndBlock.Statements | Where-Object {
                $_ -is [System.Management.Automation.Language.AssignmentStatementAst] -and $_.Left.Extent.Text -in $names })
        $statements | Should -HaveCount 3
        $script:Level = [scriptblock]::Create(
            "[CmdletBinding()]param([switch]`$Quiet)`n$($statements.Extent.Text -join "`n")`n`$logLevel")
    }

    It 'is <Expected> for <Switches>' -ForEach @(
        @{ Switches = '-Verbose'; Given = @{ Verbose = $true }; Expected = 'verbose' }
        @{ Switches = '-Debug'; Given = @{ Debug = $true }; Expected = 'debug' }
        @{ Switches = '-Verbose:$false -Debug:$false'; Given = @{ Verbose = $false; Debug = $false }; Expected = 'normal' }
        @{ Switches = '-Verbose -Debug:$false'; Given = @{ Verbose = $true; Debug = $false }; Expected = 'verbose' }
        @{ Switches = '-Quiet -Verbose'; Given = @{ Quiet = $true; Verbose = $true }; Expected = 'quiet' }
        @{ Switches = 'none'; Given = @{}; Expected = 'normal' }
    ) {
        & $Level @Given | Should -BeExactly $Expected
    }
}
