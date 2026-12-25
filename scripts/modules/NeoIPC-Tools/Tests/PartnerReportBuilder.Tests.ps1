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
    $script:InvokeBuilder = {
        param($StubsDir, $QuartoLog, $Arguments)
        $savedPath = $env:PATH
        $savedQuartoLog = ${env:NEOIPC_FAKE_QUARTO_LOG}
        try {
            $env:PATH = "$StubsDir$([System.IO.Path]::PathSeparator)$savedPath"
            ${env:NEOIPC_FAKE_QUARTO_LOG} = $QuartoLog
            $stdout = & $PwshPath -NoProfile -NonInteractive -File $BuilderPath @Arguments 2>&1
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
}
