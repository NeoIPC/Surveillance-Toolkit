#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests that a report builder's tab-completion offers only languages it takes.

.DESCRIPTION
    Each report builder completes its locale parameter from the languages its
    report builds in — the sources that stand and their generated texts beside
    them — so a value a user reaches through completion is one the script
    takes: Resolve-NeoIPCLocaleQmd answers with a file instead of refusing. The
    test extracts each script's ArgumentCompleter from the parsed file, invokes
    it as the shell does on Tab, and hands every offered value to the same
    resolver the builder's pre-flight calls. Where no report has had its
    localization run, completion therefore offers English alone; where one
    language's texts stand, it is offered beside English. The suite writes such
    a texts stand-in at its real path for one language, and removes exactly
    what it wrote.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/LocaleCompletion.Tests.ps1
#>

Import-Module (Join-Path $PSScriptRoot '..') -Force

# The locale parameter each script completes and the base name of its report. Held at
# discovery scope because -ForEach on the Describe below is bound during discovery,
# before BeforeAll runs.
$Completers = @(
    @{ Script = 'Build-ValidationReport.ps1'; Parameter = 'OutputLocale'; BaseName = 'Validation-Report' }
    @{ Script = 'Build-PatientDataReport.ps1'; Parameter = 'OutputLocale'; BaseName = 'Patient-Data-Report' }
    @{ Script = 'Build-PartnerCertificate.ps1'; Parameter = 'OutputLocale'; BaseName = 'Partner-Certificate' }
    @{ Script = 'Build-PartnerReport.ps1'; Parameter = 'OutputLocales'; BaseName = 'Partner-Report' }
    @{ Script = 'Build-ReferenceReport.ps1'; Parameter = 'OutputLocales'; BaseName = 'Reference-Report' }
)

BeforeAll {
    $script:ScriptsDir = Join-Path $PSScriptRoot '..' '..' '..'
    $script:ReportsDir = Join-Path $ScriptsDir '..' 'reports'

    # The completer script block as the shell runs it: read out of the parsed script
    # and invoked with an empty word to complete. The extracted block binds
    # $PSScriptRoot to the directory of the file it was parsed from, so it locates
    # the report directory the very way the running builder's completion does.
    $script:InvokeCompleter = {
        param($ScriptPath, $ParameterName)
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$tokens, [ref]$errors)
        $errors.Count | Should -Be 0 -Because "the parsed script $ScriptPath must be free of syntax errors"
        $param = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.ParamBlockAst] }, $true) |
            ForEach-Object { $_.Parameters } |
            Where-Object { $_.Name.VariablePath.UserPath -eq $ParameterName } |
            Select-Object -First 1
        $param | Should -Not -BeNullOrEmpty -Because "$ScriptPath must declare the parameter $ParameterName"
        $attribute = $param.Attributes |
            Where-Object { $_.TypeName.Name -eq 'ArgumentCompleter' } |
            Select-Object -First 1
        $attribute | Should -Not -BeNullOrEmpty -Because "$ParameterName of $ScriptPath must carry an ArgumentCompleter"
        $completer = $attribute.FindAll({ param($node) $node -is [System.Management.Automation.Language.ScriptBlockAst] }, $true) |
            Select-Object -First 1
        @(& $completer.GetScriptBlock() 'Test-Completer' $ParameterName '' $null @{})
    }

    # The languages the report directory makes, read file by file and not through
    # the function under test: English while the unsuffixed source stands, and every
    # further language whose suffixed source and generated texts both stand.
    $script:BuildableFromFiles = {
        param($ReportDir, $BaseName)
        $buildable = @()
        if (Test-Path -LiteralPath (Join-Path $ReportDir "$BaseName.qmd")) { $buildable += 'en' }
        foreach ($language in (Get-ChildItem -LiteralPath $ReportDir -File -Filter "$BaseName.*.qmd" |
            ForEach-Object { ($_.BaseName -split '\.', 3)[1] })) {
            if (Test-Path -LiteralPath (Join-Path $ReportDir "content.$language" '_sR.yaml')) { $buildable += $language }
        }
        @($buildable | Sort-Object -Unique)
    }
}

Describe 'A builder completes only the languages its report builds in' -ForEach $Completers {
    It '<Script> offers exactly the languages whose source and texts stand' {
        # The expected set is read off the report directory itself, and not from
        # the offered values: an enumeration that resolved nowhere would still
        # offer the appended 'en' and pass an assertion over nonemptiness alone.
        $reportDir = Join-Path $ReportsDir $BaseName
        $expected = @(& $BuildableFromFiles $reportDir $BaseName)
        $offered = @(& $InvokeCompleter (Join-Path $ScriptsDir $Script) $Parameter | Sort-Object)
        $offered | Should -BeExactly $expected -Because "the report builds in $(($expected -join ', ')) and completion must list exactly those"
    }

    It '<Script> offers English alone where no language has its texts' {
        $reportDir = Join-Path $ReportsDir $BaseName
        $withTexts = @(Get-ChildItem -LiteralPath $reportDir -File -Filter "$BaseName.*.qmd" |
            ForEach-Object { ($_.BaseName -split '\.', 3)[1] } |
            Where-Object { Test-Path -LiteralPath (Join-Path $reportDir "content.$_" '_sR.yaml') })
        if ($withTexts.Count -gt 0) {
            Set-ItResult -Skipped -Because "this checkout holds the texts of $(($withTexts -join ', ')), so no textless checkout is at hand"
            return
        }
        $offered = @(& $InvokeCompleter (Join-Path $ScriptsDir $Script) $Parameter)
        $offered | Should -BeExactly 'en' -Because 'a checkout without any generated texts builds English alone'
    }

    It '<Script> offers a language whose texts stand beside English' {
        $reportDir = Join-Path $ReportsDir $BaseName
        $chosen = @(Get-ChildItem -LiteralPath $reportDir -File -Filter "$BaseName.*.qmd" |
            ForEach-Object { ($_.BaseName -split '\.', 3)[1] } |
            Where-Object { -not (Test-Path -LiteralPath (Join-Path $reportDir "content.$_" '_sR.yaml')) } |
            Sort-Object | Select-Object -First 1)
        if ($chosen.Count -eq 0) {
            Set-ItResult -Skipped -Because 'every language this report has a source for already has its texts'
            return
        }
        $language = $chosen[0]
        # The stand-in goes at the very path scripts/Invoke-Localization.ps1 -Update
        # writes, and the finally below removes exactly what this block wrote; where
        # the directory of another language stands untouched, it stays.
        $textsDir = Join-Path $reportDir "content.$language"
        $madeDir = -not (Test-Path -LiteralPath $textsDir)
        if ($madeDir) { New-Item -ItemType Directory -Path $textsDir | Out-Null }
        try {
            Set-Content -LiteralPath (Join-Path $textsDir '_sR.yaml') -Value 'strings: {}' -Encoding utf8NoBOM
            # Equality, not mere membership: a completion that offered every
            # source language whatever its texts would contain this one too.
            $offered = @(& $InvokeCompleter (Join-Path $ScriptsDir $Script) $Parameter | Sort-Object)
            $expected = @(& $BuildableFromFiles $reportDir $BaseName)
            $offered | Should -BeExactly $expected -Because "the texts written, the report builds in $(($expected -join ', ')) and completion must list exactly those"
            $offered | Should -Contain $language -Because 'the language whose texts stand is buildable and must be offered'
            $offered | Should -Contain 'en' -Because 'English stands beside it'
        }
        finally {
            Remove-Item -LiteralPath (Join-Path $textsDir '_sR.yaml') -Force -ErrorAction SilentlyContinue
            if ($madeDir -and (@(Get-ChildItem -LiteralPath $textsDir -Force).Count -eq 0)) {
                Remove-Item -LiteralPath $textsDir -Force -Recurse -ErrorAction SilentlyContinue
            }
        }
    }

    It '<Script> offers what its build takes, from the same call' {
        $reportDir = Join-Path $ReportsDir $BaseName
        $offered = @(& $InvokeCompleter (Join-Path $ScriptsDir $Script) $Parameter | Sort-Object)
        $accepted = @(Get-NeoIPCReportLanguages -ReportDirPath $reportDir -BaseName $BaseName | Sort-Object)
        $offered | Should -BeExactly $accepted -Because 'completion and the refusal must read the languages from one call'
        foreach ($value in $offered) {
            # Called outside Should so its result is visible: a refusal fails
            # this test as its own error, and the offered language's file must
            # be the one that actually stands.
            $resolved = Resolve-NeoIPCLocaleQmd -ReportDirPath $reportDir `
                -BaseName $BaseName -Locale $value
            Test-Path -LiteralPath $resolved |
                Should -BeTrue -Because "completion offered '$value', whose file must stand"
        }
    }
}
