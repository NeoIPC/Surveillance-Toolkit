#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for the Partner Report builder's switch forwarding to the render.

.DESCRIPTION
    Runs the real scripts/Build-PartnerReport.ps1 in DataFile mode in a child pwsh whose
    PATH leads with a stub quarto that records its arguments and answers success. The
    Rscript the child finds stays the real one: the builder decodes its data file in R to
    read the unit codes back, and the fixture is made by that same R, because the serialized
    shape belongs to the installed jsonlite. No DHIS2 instance is reached.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/PartnerReportBuilder.Tests.ps1
#>

BeforeAll {
    $script:ScriptsDir = Join-Path $PSScriptRoot '..' '..' '..'
    $script:BuilderPath = (Resolve-Path (Join-Path $ScriptsDir 'Build-PartnerReport.ps1')).Path
    $script:PwshPath = (Get-Command pwsh).Source

    # A child pwsh whose PATH leads with the stub quarto, run with -File; returns the child's
    # exit code and output lines. The fake environment variable tells the stub where to log.
    # The caller's PATH is restored in finally, as in-process environment assignments persist.
    # $RunScript replaces the builder file when a test must invoke it through a script of its
    # own — the way a typed command line reaches an array parameter as an array literal, which
    # -File's own binder does not do.
    $script:InvokeBuilder = {
        param($StubsDir, $QuartoLog, $Arguments, $RunScript)
        $savedPath = $env:PATH
        $savedQuartoLog = ${env:NEOIPC_FAKE_QUARTO_LOG}
        try {
            $env:PATH = "$StubsDir$([System.IO.Path]::PathSeparator)$savedPath"
            ${env:NEOIPC_FAKE_QUARTO_LOG} = $QuartoLog
            if ($RunScript) {
                $stdout = & $PwshPath -NoProfile -NonInteractive -File $RunScript @Arguments 2>&1
            } else {
                $stdout = & $PwshPath -NoProfile -NonInteractive -File $BuilderPath @Arguments 2>&1
            }
            [pscustomobject]@{
                Exit  = $LASTEXITCODE
                Lines = @($stdout | ForEach-Object { "$_" })
            }
        }
        finally {
            $env:PATH = $savedPath
            if ($null -eq $savedQuartoLog) {
                [Environment]::SetEnvironmentVariable('NEOIPC_FAKE_QUARTO_LOG', [NullString]::Value, 'Process')
            } else {
                [Environment]::SetEnvironmentVariable('NEOIPC_FAKE_QUARTO_LOG', $savedQuartoLog, 'Process')
            }
        }
    }

    # The -P argument pairs a stubbed quarto recorded, as 'key:value' strings.
    $script:QuartoParams = {
        param($QuartoLog)
        if (-not (Test-Path -LiteralPath $QuartoLog)) { return @() }
        $lines = Get-Content -LiteralPath $QuartoLog
        for ($i = 0; $i -lt $lines.Count - 1; $i++) {
            if ($lines[$i] -eq '-P') { $lines[$i + 1] }
        }
    }

    # The builder requires the report's own generated texts in every non-English
    # language it renders, which scripts/Invoke-Localization.ps1 -Update writes into
    # content.<language>/_sR.yaml beside the source. This suite renders the report's
    # translated sources, and the test job has no localization run; where the texts
    # of a language do not stand, a stand-in goes at that generated path, and the
    # AfterAll below removes exactly what this block wrote. Where the real files
    # stand, this writes nothing and they stay untouched through the run.
    $reportDir = Join-Path $ScriptsDir '..' 'reports' 'Partner-Report'
    $script:StandInTexts = @()
    $script:StandInTextDirs = @()
    $languages = Get-ChildItem -LiteralPath $reportDir -File -Filter 'Partner-Report.*.qmd' |
        ForEach-Object { ($_.BaseName -split '\.', 3)[1] }
    foreach ($language in $languages) {
        $textsDir = Join-Path $reportDir "content.$language"
        $textsFile = Join-Path $textsDir '_sR.yaml'
        if (Test-Path -LiteralPath $textsFile) { continue }
        if (-not (Test-Path -LiteralPath $textsDir)) {
            New-Item -ItemType Directory -Path $textsDir | Out-Null
            $script:StandInTextDirs += $textsDir
        }
        Set-Content -LiteralPath $textsFile -Value '# Test stand-in for the report texts of this language, written by this suite in place of a run of scripts/Invoke-Localization.ps1.' -Encoding utf8NoBOM
        $script:StandInTexts += $textsFile
    }
}

AfterAll {
    foreach ($textsFile in $script:StandInTexts) {
        Remove-Item -LiteralPath $textsFile -Force -ErrorAction SilentlyContinue
    }
    foreach ($textsDir in $script:StandInTextDirs) {
        if ((Test-Path -LiteralPath $textsDir -PathType Container) -and (@(Get-ChildItem -LiteralPath $textsDir -Force).Count -eq 0)) {
            Remove-Item -LiteralPath $textsDir -Force -Recurse -ErrorAction SilentlyContinue
        }
    }
}

# Decided during discovery, so that it can gate -Skip: the builder decodes its data file in R.
$script:RscriptAvailable = [bool](Get-Command -Name Rscript -ErrorAction SilentlyContinue)

Describe 'The partner builder edition surface: switch forwarding' -Skip:(-not $script:RscriptAvailable) {
    BeforeAll {
        $script:StubsDir = Join-Path $TestDrive 'stubs'
        New-Item -ItemType Directory -Path $StubsDir | Out-Null
        # The builder calls Test-QuartoInstallation before rendering, and that
        # function joins the output of `quarto check install` and `quarto check
        # knitr`, which throws on an empty answer — a silent stub was observed to
        # fail the build. The stub therefore prints an okay line.
        @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
if ($args.Length -gt 0 -and $args[0] -eq 'check') { Write-Output 'Quarto installation check ok.' }
Add-Content -LiteralPath ${env:NEOIPC_FAKE_QUARTO_LOG} -Value $args
exit 0
'@ | Set-Content -LiteralPath (Join-Path $StubsDir 'quarto.ps1') -Encoding utf8NoBOM
        $script:QuartoLog = Join-Path $TestDrive 'quarto-args.txt'

        $gen = Join-Path $TestDrive 'make-partner-dataset.R'
        @'
args <- commandArgs(trailingOnly = TRUE)
writeLines(jsonlite::serializeJSON(structure(
    list(metadata = list(own = list(dataset_options = list(department_filter = c('NEO_TEST_A'))))),
    class = 'neoipcr_bnch_ds')), args[[1]])
'@ | Set-Content -LiteralPath $gen -Encoding utf8NoBOM
        $script:Dataset = Join-Path $TestDrive 'partner-dataset.json'
        & Rscript --vanilla $gen $Dataset
        if ($LASTEXITCODE -ne 0) {
            throw "The R fixture writer failed with exit code $LASTEXITCODE."
        }
        # The references of a class and of the overall report, and, where a third path is given,
        # a department's stored comparison with that class.
        $script:MakeReferences = Join-Path $TestDrive 'make-references.R'
        @'
args <- commandArgs(trailingOnly = TRUE)
write <- function(x, path) writeLines(jsonlite::serializeJSON(x), path)
reference <- function(...) structure(
    list(metadata = list(dataset_options = list(...))),
    class = c('neoipcr_ref_ds', 'neoipcr_rep_ds'))
class <- reference(birth_weight_from = 500L, birth_weight_to = 999L)
write(class, args[[1]])
write(reference(), args[[2]])
if (length(args) > 2L) write(structure(
    list(metadata = list(own = list(dataset_options = list(department_filter = 'NEO_TEST_A')),
                         ref = class$metadata)), class = 'neoipcr_bnch_ds'), args[[3]])
'@ | Set-Content -LiteralPath $MakeReferences -Encoding utf8NoBOM
        # The files that a build names to Quarto, and the one of the build itself.
        $script:NamesOf = {
            param([string]$Out)
            $words = @(Get-Content -LiteralPath $QuartoLog)
            @(for ($i = 0; $i -lt $words.Count; $i++) { if ($words[$i] -ceq '-o') { $words[$i + 1] } })
            (Get-ChildItem -LiteralPath $Out -Filter '*-Build.json').Name
        }
    }

    Context 'A build that names neither switch forwards neither key' {
        BeforeAll {
            $script:Out = Join-Path $TestDrive 'out-defaults'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog @(
                '-DataFile', $Dataset, '-OutputDir', $Out
            )
        }

        It 'leaves both keys to the report defaults' {
            $params = & $QuartoParams $QuartoLog
            # Read one forwarded unconditionally in DataFile mode first, so the
            # absence assertions below cannot hold on a render that never ran.
            @($params | Where-Object { $_ -like 'unitCodes:*' }) | Should -BeExactly "unitCodes:'NEO_TEST_A'"
            @($params | Where-Object { $_ -like 'includeIntroductionTexts:*' }) | Should -BeNullOrEmpty
            @($params | Where-Object { $_ -like 'includeSsiRateGroupsAndStrata:*' }) | Should -BeNullOrEmpty
        }

        It 'still renders' {
            $Result.Exit | Should -Be 0
        }
    }

    Context 'A build of the <Format> format' -ForEach @(
        @{ Format = 'html'; Embeds = $true }
        @{ Format = 'pdf'; Embeds = $false }
        @{ Format = 'docx'; Embeds = $false }
    ) {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive "out-format-$Format"
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog @(
                '-DataFile', $Dataset, '-OutputDir', $Out, '-OutputFormats', $Format
            )
        }

        It 'asks Quarto to embed the figures: <Embeds>' {
            # Quarto writes the figures of every HTML report rendered from one .qmd to files of the
            # same names, so without this a department's report shows another department's figures.
            $Result.Exit | Should -Be 0
            $words = @(Get-Content -LiteralPath $QuartoLog)
            $words[$words.IndexOf('--to') + 1] | Should -BeExactly $Format
            $words -ccontains '--embed-resources' | Should -Be $Embeds
        }
    }

    Context 'A build of two HTML locales' {
        # The second locale is a language the report itself has, which keeps the test true
        # for any language set the report carries.
        # The stubbed Quarto command records the requested profile; it does not render that locale.
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-two-html-locales'

            $sources = @(Get-ChildItem -LiteralPath (Join-Path $ScriptsDir '../reports/Partner-Report') -Filter 'Partner-Report.*.qmd' |
                Sort-Object Name)
            if ($sources.Count -eq 0) {
                throw 'Partner-Report has no translated source, so the two-locale build has no second language to ask for.'
            }
            $script:SecondLocale = $sources[0].BaseName -replace '^Partner-Report\.', ''
            # The builder renders every locale under its language's profile.
            $script:SecondProfile = ($script:SecondLocale -split '[-_]')[0]

            # The runner script carries the locale array, which the native -File argument
            # list binds one token at a time and cannot express as an array.
            function Format-RunnerText {
                param([string]$Text)
                "'" + ($Text -replace "'", "''") + "'"
            }
            $runnerText = "& $(Format-RunnerText $BuilderPath) -DataFile $(Format-RunnerText $Dataset) -OutputDir $(Format-RunnerText $Out) -OutputLocales @('en', '$($script:SecondLocale)') -OutputFormats 'html'`nexit `$LASTEXITCODE"
            $runnerPath = Join-Path $StubsDir 'two-html-locales-runner.ps1'
            [System.IO.File]::WriteAllText(
                $runnerPath, $runnerText, (New-Object System.Text.UTF8Encoding $false))
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog @() $runnerPath
        }

        It 'asks each locale''s HTML render to embed its figures once' {
            $Result.Exit | Should -Be 0
            $words = @(Get-Content -LiteralPath $QuartoLog)
            $renderStarts = @(0..($words.Count - 1) | Where-Object { $words[$_] -eq 'render' })
            $renderStarts.Count | Should -Be 2 -Because 'both locales must reach Quarto'

            $profiles = @()
            for ($i = 0; $i -lt $renderStarts.Count; $i++) {
                $end = if ($i + 1 -lt $renderStarts.Count) { $renderStarts[$i + 1] } else { $words.Count }
                $command = @($words[$renderStarts[$i]..($end - 1)])
                $command[$command.IndexOf('--to') + 1] | Should -BeExactly 'html'
                @($command | Where-Object { $_ -eq '--embed-resources' }).Count |
                    Should -Be 1 -Because 'every HTML render, not only the English one, must embed its figures'
                $profiles += $command[$command.IndexOf('--profile') + 1]
            }
            $profiles | Sort-Object | Should -Be (@('en', $SecondProfile) | Sort-Object)
        }
    }

    Context 'The introduction-texts switch given hides them' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-intro-on'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog @(
                '-DataFile', $Dataset, '-OutputDir', $Out, '-HideIntroductionTexts'
            )
        }

        It 'hands the render the hiding value' {
            $Result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeIntroductionTexts:*' }) |
                Should -BeExactly 'includeIntroductionTexts:false'
        }
    }

    Context 'The introduction-texts switch given false keeps them' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-intro-off'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog @(
                '-DataFile', $Dataset, '-OutputDir', $Out, '-HideIntroductionTexts:$false'
            )
        }

        It 'hands the render the keeping value the explicit name asks for' {
            $Result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeIntroductionTexts:*' }) |
                Should -BeExactly 'includeIntroductionTexts:true'
        }
    }

    Context 'The methods-texts switch given hides them' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-methods-on'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog @(
                '-DataFile', $Dataset, '-OutputDir', $Out, '-HideMethodsTexts'
            )
        }

        It 'hands the render the hiding value' {
            $Result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeMethodsTexts:*' }) |
                Should -BeExactly 'includeMethodsTexts:false'
        }
    }

    Context 'The methods-texts switch given false keeps them' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-methods-off'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog @(
                '-DataFile', $Dataset, '-OutputDir', $Out, '-HideMethodsTexts:$false'
            )
        }

        It 'hands the render the keeping value the explicit name asks for' {
            $Result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeMethodsTexts:*' }) |
                Should -BeExactly 'includeMethodsTexts:true'
        }
    }

    Context 'The render announces the neoipcr it loaded' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            # A second stub directory, so the render answers with the line the loader
            # really prints. A [Console]::Error.WriteLine in a stub .ps1 would bypass the
            # builder's 2>&1 by handle inheritance and reach the harness unread, so the
            # line goes into the pipeline the builder classifies. Red without the
            # announcement branch in this builder's own render loop: the line then
            # falls to Write-Verbose and never reaches the child's output.
            $script:AnnounceStubsDir = Join-Path $TestDrive 'announce-stubs'
            New-Item -ItemType Directory -Path $AnnounceStubsDir | Out-Null
            @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
if ($args.Length -gt 0 -and $args[0] -eq 'check') { Write-Output 'Quarto installation check ok.' }
if ($args.Length -gt 0 -and $args[0] -eq 'render') {
    Write-Output 'Loading neoipcr from source: C:/src/neoipcr'
}
Add-Content -LiteralPath ${env:NEOIPC_FAKE_QUARTO_LOG} -Value $args
exit 0
'@ | Set-Content -LiteralPath (Join-Path $AnnounceStubsDir 'quarto.ps1') -Encoding utf8NoBOM
            $script:Out = Join-Path $TestDrive 'out-announce'
            $script:Result = & $InvokeBuilder $AnnounceStubsDir $QuartoLog @(
                '-DataFile', $Dataset, '-OutputDir', $Out
            )
        }

        It 'shows the loader line at normal verbosity' {
            $Result.Exit | Should -Be 0
            $Result.Lines | Should -Contain 'Loading neoipcr from source: C:/src/neoipcr'
        }
    }

    Context 'The outlier-interpretation switch given hides it' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-outlier-on'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog @(
                '-DataFile', $Dataset, '-OutputDir', $Out, '-HideOutlierInterpretation'
            )
        }

        It 'hands the render the hiding value' {
            $Result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeOutlierInterpretation:*' }) |
                Should -BeExactly 'includeOutlierInterpretation:false'
        }
    }

    Context 'The outlier-interpretation switch given false shows it' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-outlier-off'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog @(
                '-DataFile', $Dataset, '-OutputDir', $Out, '-HideOutlierInterpretation:$false'
            )
        }

        It 'hands the render the showing value the explicit name asks for' {
            # The report default hides the interpretation, so this is the case
            # where an ignored name asks for the opposite of what prints.
            $Result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeOutlierInterpretation:*' }) |
                Should -BeExactly 'includeOutlierInterpretation:true'
        }
    }

    Context 'The groups-and-strata switch given shows them' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-ssi-columns-on'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog @(
                '-DataFile', $Dataset, '-OutputDir', $Out, '-IncludeSsiRateGroupsAndStrata'
            )
        }

        It 'lifts the table default of hiding them' {
            $Result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeSsiRateGroupsAndStrata:*' }) |
                Should -BeExactly 'includeSsiRateGroupsAndStrata:true'
        }
    }

    Context 'The groups-and-strata switch given false keeps them hidden' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-ssi-columns-off'
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog @(
                '-DataFile', $Dataset, '-OutputDir', $Out, '-IncludeSsiRateGroupsAndStrata:$false'
            )
        }

        It 'hands the render the hiding value the explicit name asks for' {
            $Result.Exit | Should -Be 0
            $params = & $QuartoParams $QuartoLog
            @($params | Where-Object { $_ -like 'includeSsiRateGroupsAndStrata:*' }) |
                Should -BeExactly 'includeSsiRateGroupsAndStrata:false'
        }
    }

    Context 'A data file on a drive that the caller made' {
        It 'is read by R and handed to the render by a path that both know' {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $runner = Join-Path $TestDrive 'runner-drive.ps1'
            Set-Content -LiteralPath $runner -Encoding utf8NoBOM -Value @(
                "New-PSDrive -Name Own -PSProvider FileSystem -Root '$((Split-Path -Parent $Dataset).Replace("'", "''"))' | Out-Null"
                "& '$($BuilderPath.Replace("'", "''"))' -DataFile 'Own:/$(Split-Path -Leaf $Dataset)' -OutputDir '$((Join-Path $TestDrive 'out-drive').Replace("'", "''"))' -OutputFormats html"
                'exit $LASTEXITCODE')
            $result = & $InvokeBuilder $StubsDir $QuartoLog @() $runner
            $result.Exit | Should -Be 0 -Because ($result.Lines -join "`n")
            $value = @(& $QuartoParams $QuartoLog | Where-Object { $_ -like 'partnerDataFile:*' })
            $value | Should -HaveCount 1
            [System.IO.Path]::GetFullPath($value[0].Substring('partnerDataFile:'.Length).Trim("'"), (Join-Path $ScriptsDir '..' 'reports' 'Partner-Report')) |
                Should -Be ([System.IO.Path]::GetFullPath($Dataset))
        }
    }

    Context 'A build of two departments whose renders fail' {
        It 'renders the second one too, whatever its session does with errors: <_>' -ForEach 'Continue', 'Stop', 'SilentlyContinue' {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $stubs = Join-Path $TestDrive "stubs-failing-$_"
            Copy-Item -Recurse -LiteralPath $StubsDir -Destination $stubs
            $stub = Join-Path $stubs 'quarto.ps1'
            Set-Content -LiteralPath $stub -Encoding utf8NoBOM -Value (
                (Get-Content -LiteralPath $stub -Raw) -replace 'exit 0\s*$', "if (`$args -contains 'render') { 'ERROR: the stand-in cannot render.'; exit 1 }")
            $two = Join-Path $TestDrive 'two-departments.json'
            Set-Content -LiteralPath $two -Encoding utf8NoBOM -Value (
                (Get-Content -LiteralPath $Dataset -Raw) -replace '"NEO_TEST_A"', '"NEO_TEST_A", "NEO_TEST_B"')
            $runner = Join-Path $stubs 'runner.ps1'
            Set-Content -LiteralPath $runner -Encoding utf8NoBOM -Value @(
                "`$global:ErrorActionPreference = '$_'"
                "& '$($BuilderPath.Replace("'", "''"))' -DataFile '$($two.Replace("'", "''"))' -OutputDir '$((Join-Path $TestDrive 'out-failing').Replace("'", "''"))' -OutputFormats html"
                'exit $LASTEXITCODE')
            $result = & $InvokeBuilder $stubs $QuartoLog @() $runner
            $result.Exit | Should -Be 1
            @(& $QuartoParams $QuartoLog | Where-Object { $_ -like 'unitCodes:*' }) |
                Should -BeExactly "unitCodes:'NEO_TEST_A'", "unitCodes:'NEO_TEST_B'"
        }
    }

    Context 'The overall reference beside that of a class' {
        BeforeAll {
            # An online build asks DHIS2 for its departments and starts the data generation. Both
            # are stood in for: the first in a copy of the builder's tree, whose module defines the
            # function a second time, the second by a program that records its arguments. The host
            # named below resolves nowhere, so a stand-in that fails can reach no instance.
            $tree = Join-Path $TestDrive 'tree'
            $moduleCopy = Join-Path $tree 'scripts/modules/NeoIPC-Tools'
            $script:ReportCopy = Join-Path $tree 'reports/Partner-Report'
            $null = New-Item -ItemType Directory -Path $moduleCopy, $ReportCopy
            $module = Join-Path $ScriptsDir 'modules/NeoIPC-Tools'
            Get-ChildItem -LiteralPath $module | Where-Object Name -NE 'Tests' |
                Copy-Item -Destination $moduleCopy -Recurse
            Add-Content -LiteralPath (Join-Path $moduleCopy 'Public/OrgUnits.ps1') -Value "`nfunction Get-NeoIPCDepartments { 'NEO_TEST_A' }"
            Get-ChildItem -LiteralPath (Join-Path $ScriptsDir '../reports/Partner-Report') -File |
                Copy-Item -Destination $ReportCopy
            $script:BuilderCopy = Join-Path $tree 'scripts/Build-PartnerReport.ps1'
            Copy-Item -LiteralPath $BuilderPath -Destination $BuilderCopy
            $script:OnlineStubs = Join-Path $TestDrive 'stubs-online'
            Copy-Item -LiteralPath $StubsDir -Destination $OnlineStubs -Recurse
            $script:RscriptLog = Join-Path $TestDrive 'rscript-args.txt'
            # The build reads the reference's class in R itself, by an expression.
            $null = New-Item -ItemType Directory -Path (Join-Path $tree 'reports/common')
            Copy-Item -LiteralPath (Join-Path $ScriptsDir '../reports/common/reference-editions.R') -Destination (Join-Path $tree 'reports/common')
            @"
#!/usr/bin/env pwsh
#Requires -Version 7.6
if (`$args -ccontains '-e') {
    & '$((Get-Command -Name Rscript).Source.Replace("'", "''"))' @args
    exit `$LASTEXITCODE
}
Add-Content -LiteralPath '$($RscriptLog.Replace("'", "''"))' -Value `$args
exit 0
"@ | Set-Content -LiteralPath (Join-Path $OnlineStubs 'Rscript.ps1') -Encoding utf8NoBOM
            $script:ClassReference = Join-Path $TestDrive 'class-reference.json'
            $script:OverallReference = Join-Path $TestDrive 'overall-reference.json'
            & Rscript --vanilla $script:MakeReferences $ClassReference $OverallReference
            if ($LASTEXITCODE -ne 0) { throw "The R fixture writer failed with exit code $LASTEXITCODE." }
            # The root of a drive that the caller made, beside the report's folder and not above it.
            $script:OwnDrive = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'own-drive')).FullName
            # A synthetic token in the shape of a DHIS2 one.
            $script:InvokeOnline = {
                param($Name, $Arguments)
                Remove-Item -LiteralPath $QuartoLog, $RscriptLog -ErrorAction SilentlyContinue
                $wrapper = Join-Path $TestDrive "invoke-$Name.ps1"
                $text = "New-PSDrive -Name Own -PSProvider FileSystem -Root '$($OwnDrive.Replace("'", "''"))' | Out-Null`n" +
                    "& '$($BuilderCopy.Replace("'", "''"))' -Dhis2Hostname invalid.invalid " +
                    "-Token 'd2p_$('a' * 44)ABC123' -OutputFormats json, pdf " +
                    "-OutputDir '$((Join-Path $TestDrive "out-$Name").Replace("'", "''"))' $Arguments`n" + 'exit $LASTEXITCODE'
                [System.IO.File]::WriteAllText($wrapper, $text)
                & $InvokeBuilder $OnlineStubs $QuartoLog @() $wrapper
            }
        }

        It 'reaches the data generation and the render, each beside the one compared with, from <From>' -ForEach @(
            @{ From = 'a full path'; Drive = $false }
            @{ From = 'a drive that the caller made'; Drive = $true }
        ) {
            $class, $overall = $ClassReference, $OverallReference |
                ForEach-Object { $Drive ? (Copy-Item -LiteralPath $_ -Destination $OwnDrive -PassThru).FullName : $_ }
            $named = $class, $overall | ForEach-Object { $Drive ? "Own:/$(Split-Path -Leaf $_)" : $_ }
            $result = & $InvokeOnline 'overall' "-ReferenceDataFile '$($named[0])' -OverallReferenceDataFile '$($named[1])'"
            $result.Exit | Should -Be 0 -Because ($result.Lines -join "`n")
            $rArgs = @(Get-Content -LiteralPath $RscriptLog)
            foreach ($file in @{ '--referenceDataFile' = $class; '--overallReferenceDataFile' = $overall }.GetEnumerator()) {
                $rArgs | Should -Contain $file.Key
                [System.IO.Path]::GetFullPath($rArgs[$rArgs.IndexOf($file.Key) + 1]) | Should -Be $file.Value
            }
            # The render reads the files from the report's directory.
            $params = & $QuartoParams $QuartoLog
            foreach ($file in @{ referenceDataFile = $class; overallReferenceDataFile = $overall }.GetEnumerator()) {
                $value = @($params | Where-Object { $_ -like "$($file.Key):*" })
                $value | Should -HaveCount 1
                $path = $value[0].Substring($file.Key.Length + 1).Trim("'")
                [System.IO.Path]::GetFullPath($path, $ReportCopy) | Should -Be $file.Value
            }
        }

        It 'names <Reference> in the files as <Name>, and the time as the build report does' -ForEach @(
            @{ Reference = 'the class compared with'; Name = '.500-999-g'; File = 'class-reference.json' }
            @{ Reference = 'the overall reference'; Name = ''; File = 'overall-reference.json' }
            @{ Reference = 'no reference'; Name = ''; File = $null }
        ) {
            $arguments = '-JsonReport'
            if ($File) { $arguments += " -ReferenceDataFile '$(Join-Path $TestDrive $File)'" }
            $result = & $InvokeOnline "names$Name-$([bool]$File)" $arguments
            $result.Exit | Should -Be 0 -Because ($result.Lines -join "`n")
            $rArgs = @(Get-Content -LiteralPath $RscriptLog)
            $stored = Split-Path -Leaf $rArgs[$rArgs.IndexOf('--file') + 1]
            $report, $build = & $NamesOf (Join-Path $TestDrive "out-names$Name-$([bool]$File)")
            $time = $build -replace '_NeoIPC.*$', ''
            $time | Should -Match '^\d{4}-\d\d-\d\d_\d{6}Z$'
            $report | Should -BeExactly "${time}_NeoIPC-Surveillance-Partner-Report_NEO_TEST_A$Name.en.pdf"
            $stored | Should -BeExactly "${time}_NeoIPC-Surveillance-Partner-Data_NEO_TEST_A$Name.json"
        }

        It 'names the class of a stored comparison, whatever other reference the call gives' {
            $stored = Join-Path $TestDrive 'stored-comparison.json'
            & Rscript --vanilla $MakeReferences (Join-Path $TestDrive 'again-1.json') (Join-Path $TestDrive 'again-2.json') $stored
            $out = Join-Path $TestDrive 'out-stored-comparison'
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $result = & $InvokeBuilder $StubsDir $QuartoLog @('-DataFile', $stored, '-ReferenceDataFile', $OverallReference, '-OutputFormats', 'pdf', '-OutputDir', $out, '-JsonReport')
            $result.Exit | Should -Be 0 -Because ($result.Lines -join "`n")
            (& $NamesOf $out)[0] | Should -Match '_NEO_TEST_A\.500-999-g\.en\.pdf$'
        }

        It 'is refused <What>' -ForEach @(
            @{ What = 'without a reference to compare with'; Name = 'alone'; Class = $false; File = 'overall-reference.json'; Message = 'lends its design effects to a comparison' }
            @{ What = 'where its file does not exist'; Name = 'missing'; Class = $true; File = 'no-such-file.json'; Message = 'Overall reference data file not found' }
        ) {
            $arguments = "-OverallReferenceDataFile '$(Join-Path $TestDrive $File)'"
            if ($Class) { $arguments += " -ReferenceDataFile '$ClassReference'" }
            $result = & $InvokeOnline $Name $arguments
            $result.Exit | Should -Not -Be 0
            ($result.Lines -join ' ') -replace '\s+', ' ' | Should -Match ([regex]::Escape($Message))
            Test-Path -LiteralPath $RscriptLog | Should -BeFalse
            Test-Path -LiteralPath $QuartoLog | Should -BeFalse
        }
    }

    Context 'An interval list mixing none with a component stops the build' {
        BeforeAll {
            Remove-Item -LiteralPath $QuartoLog -ErrorAction SilentlyContinue
            $script:Out = Join-Path $TestDrive 'out-mixed-ci'
            # The typed command line's `none,rate` is an array literal to its parser;
            # -File's binder does not form one from separate arguments (it reports a
            # positional parameter instead), so the invocation goes through this
            # script, which spells the literal as a person types it.
            $wrapperText = ('& ''__BUILDER'' -DataFile ''__DATA'' -OutputDir ''__OUT'' -ConfidenceIntervals none,rate' + "`n" + 'exit $LASTEXITCODE')
            $wrapperText = $wrapperText.
                Replace('__BUILDER', $BuilderPath.Replace("'", "''")).
                Replace('__DATA', $Dataset.Replace("'", "''")).
                Replace('__OUT', $Out.Replace("'", "''"))
            $script:MixedWrapper = Join-Path $TestDrive 'invoke-mixed-ci.ps1'
            [System.IO.File]::WriteAllText($MixedWrapper, $wrapperText)
            $script:Result = & $InvokeBuilder $StubsDir $QuartoLog @() $MixedWrapper
        }

        It 'ends the build with a message naming the stand-alone rule' {
            $Result.Exit | Should -Not -Be 0
            ($Result.Lines -join "`n") | Should -Match 'stand alone' -Because 'the mixed list must say what is wrong with it'
        }

        It 'stops before the render' {
            $quartoCalls = if (Test-Path -LiteralPath $QuartoLog) { @(Get-Content -LiteralPath $QuartoLog) } else { @() }
            $quartoCalls | Should -BeNullOrEmpty -Because 'a refused interval list must stop the build before the render'
        }
    }
}
