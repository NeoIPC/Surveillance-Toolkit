#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for how the report wrappers pass string parameters to Quarto.

.DESCRIPTION
    Quarto reads each -P value as YAML (parseMetadataFlagValue() in quarto-cli's
    src/command/render/flags.ts), so a value sent as a plain scalar is not always what arrives:
    a " #" tail starts a comment, ": " makes a mapping, surrounding spaces are dropped, and a
    bare "null" or a number-like word changes type. Format-QmdParamValue formats a string value as
    a single-quoted YAML scalar, which every YAML reader — Quarto's included — reads back as the
    exact text, and it refuses the four characters Quarto's -P pattern does not match over, whose
    arguments Quarto drops without a warning (the pattern's `.` excludes line feed, carriage
    return, U+2028, and U+2029).

    Booleans and numbers keep their plain form: the reports read the toggles with isTRUE() and
    keep their numeric parameters as numbers, so quoting them would hand the render text where it
    expects a boolean or a number. The cases that pin those forms are preservation guards; the
    cases that fail without the change are the string cases and the Partner Report's Boolean wire
    text: the wrapper builds the toggles as real booleans, which the helper sends as the plain
    True and False, where the lower-cased words stood before. YAML's core resolver reads either
    way as the same boolean, so the render sees the same value.

    The read-back cases parse a pair with powershell-yaml, the reader the toolkit's PowerShell
    tooling uses. A single-quoted scalar is read as the exact text by every reader the
    agreement check names, so the reading does not rest on powershell-yaml's own scalar typing;
    Quarto's reader is js-yaml 4.1.1 under QuartoJSONSchema — its import map pins the module
    specifier "yaml" to js-yaml@4.1.1 (src/import_map.json), whose load() parses the -P value in
    src/core/yaml.ts — and the case comments cite the parsing lines.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/QuartoParamQuoting.Tests.ps1
#>

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '..') -Force
    Import-Module powershell-yaml -ErrorAction Stop
    $script:ScriptsDir = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..')).Path
}

Describe 'Format-QmdParamValue' {
    It 'quotes a value whose " #" tail would start a YAML comment' {
        Format-QmdParamValue -Value "Children's Hospital #3" | Should -BeExactly "'Children''s Hospital #3'"
    }

    It 'quotes a value a ": " would turn into a mapping' {
        Format-QmdParamValue -Value 'St Mary: NICU' | Should -BeExactly "'St Mary: NICU'"
    }

    It 'keeps surrounding spaces, which a plain scalar drops' {
        Format-QmdParamValue -Value '  padded ' | Should -BeExactly "'  padded '"
    }

    It 'keeps a word a plain scalar changes type: null, a tilde, a number-like word' {
        Format-QmdParamValue -Value 'null' | Should -BeExactly "'null'"
        Format-QmdParamValue -Value '~' | Should -BeExactly "'~'"
        Format-QmdParamValue -Value '2024' | Should -BeExactly "'2024'"
    }

    It 'doubles a single quote, the one character the form must escape' {
        Format-QmdParamValue -Value 'St Mary''s "old" ward' | Should -BeExactly '''St Mary''''s "old" ward'''
    }

    It 'refuses the characters Quarto''s -P pattern drops the whole argument over' {
        # The pattern /^([^=:]+)[=:](.*)$/ (flags.ts:510 at the pinned quarto-cli) matches with a
        # dot that excludes line feed, carriage return, U+2028, and U+2029; a value containing one
        # of the four arrives as nothing, so the helper refuses them rather than pass a value Quarto
        # drops in silence. A character the dot does match over — a tab — passes through quoted.
        { Format-QmdParamValue -Value "first`nsecond" } | Should -Throw
        { Format-QmdParamValue -Value "first`rsecond" } | Should -Throw
        { Format-QmdParamValue -Value ('first' + [string][char]0x2028 + 'second') } | Should -Throw
        { Format-QmdParamValue -Value ('first' + [string][char]0x2029 + 'second') } | Should -Throw
        Format-QmdParamValue -Value "first`tsecond" | Should -BeExactly "'first`tsecond'"
    }

    It 'names the parameter in the refusal without repeating the value' {
        # The values reach the wrappers as free text and as a public address that can carry a
        # credential after a break, so the message locates the parameter and quotes no part of it.
        $value = "https://example.invalid/#/preview`nsecret-token"
        $failure = $null
        try { Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $value } catch { $failure = $_ }
        $failure | Should -Not -BeNullOrEmpty -Because 'a line break in the value is refused'
        $failure.Exception.Message | Should -Match 'dhis2PublicBaseUrl'
        $failure.Exception.Message | Should -Not -Match 'secret-token'
    }
}

Describe 'Build-QmdParamPairs' {
    It 'sends a string value as a single-quoted scalar' {
        $pair = Build-QmdParamPairs -Values @{ hospitalName = 'St Mary: NICU' }
        $pair | Should -HaveCount 2
        $pair[0] | Should -BeExactly '-P'
        $pair[1] | Should -BeExactly "hospitalName:'St Mary: NICU'"
    }

    It 'keeps a Boolean plain, which the reports'' isTRUE() checks need' {
        $pair = Build-QmdParamPairs -Values @{ includeTestData = $true }
        $pair[0] | Should -BeExactly '-P'
        $pair[1] | Should -BeExactly 'includeTestData:True'
    }

    It 'keeps a number plain, which the reports read as a number' {
        $pair = Build-QmdParamPairs -Values @{ dhis2Port = 443 }
        $pair[0] | Should -BeExactly '-P'
        $pair[1] | Should -BeExactly 'dhis2Port:443'
    }

    It 'skips null and empty values' {
        Build-QmdParamPairs -Values @{ a = $null; b = '' } | Should -HaveCount 0
    }
}

Describe 'the -P pairs as the YAML reader reads them' {
    BeforeAll {
        # Quarto splits each -P argument at the first ':' or '=' and reads only what follows as
        # YAML: /^([^=:]+)[=:](.*)$/ in parseMetadataFlagValue() (flags.ts:510 at the pinned
        # quarto-cli), whose second group goes to readYamlFromString() (src/core/yaml.ts).
        # Splitting the same way and parsing the value half is therefore what the render receives;
        # a single-quoted scalar is read as the exact text by every reader the agreement check
        # names, while powershell-yaml reproduces the type shifts a plain form suffers: the
        # comment cut, the mapping, the dropped spaces, and the null and number typings. .NET's
        # dot and $ differ from JavaScript's over exactly the four characters the helper refuses,
        # so a pair Quarto would drop could match here rather than take the Dropped branch;
        # upstream refusal makes that difference unreachable.
        $script:ReadQuartoParamValue = {
            param([string]$Pair)
            $match = [regex]::Match($Pair, '^([^=:]+)[=:](.*)$')
            if (-not $match.Success) { return [pscustomobject]@{ Dropped = $true } }
            [pscustomobject]@{ Value = (ConvertFrom-Yaml $match.Groups[2].Value) }
        }
    }

    It 'reads back a value whose " #" tail is cut off from a plain scalar' {
        $value = "Children's Hospital #3"
        $pair = Build-QmdParamPairs -Values @{ hospitalName = $value }
        & $script:ReadQuartoParamValue $pair[1] | ForEach-Object Value | Should -BeExactly $value
    }

    It 'reads back a value a plain scalar makes a mapping' {
        $value = 'St Mary: NICU'
        $pair = Build-QmdParamPairs -Values @{ hospitalName = $value }
        & $script:ReadQuartoParamValue $pair[1] | ForEach-Object Value | Should -BeExactly $value
    }

    It 'reads back the spaces a plain scalar loses' {
        $value = '  padded '
        $pair = Build-QmdParamPairs -Values @{ hospitalName = $value }
        & $script:ReadQuartoParamValue $pair[1] | ForEach-Object Value | Should -BeExactly $value
    }

    It 'reads back null as the word, not as no value' {
        $pair = Build-QmdParamPairs -Values @{ hospitalName = 'null' }
        & $script:ReadQuartoParamValue $pair[1] | ForEach-Object Value | Should -BeExactly 'null'
    }

    It 'reads back a number-like identifier as the text' {
        $pair = Build-QmdParamPairs -Values @{ patientId = '2024' }
        $value = & $script:ReadQuartoParamValue $pair[1] | ForEach-Object Value
        $value | Should -BeOfType ([string])
        $value | Should -BeExactly '2024'
    }

    It 'still reads a Boolean toggle as a Boolean and a number as a number' {
        # Preservation guard: the quoting must not reach the forms the reports type.
        $toggle = & $script:ReadQuartoParamValue (Build-QmdParamPairs -Values @{ includeTestData = $true })[1]
        $portNumber = & $script:ReadQuartoParamValue (Build-QmdParamPairs -Values @{ dhis2Port = 443 })[1]
        $toggle.Value | Should -BeOfType ([bool])
        $portNumber.Value | Should -BeOfType ([int])
    }
}

Describe 'the report wrappers pass every -P value typed or through the helper' {
    BeforeAll {
        # The sweep reads a string's Extent.Text, which carries the string's own quotes; every -P
        # key the wrappers use is lower camelCase, so that shape is what a -P value site looks like
        # to this guard, matched case-sensitively so a message string that merely opens with a
        # capital word and a colon ("WhatIf: …") is not mistaken for one. Such a site may be
        # interpolated plain only where the value is typed on the YAML side, which the wrapper's
        # own parameter type gives. Every other one must carry a Format-QmdParamValue call.
        $script:TypedSites = @{
            # The Partner Certificate prints the years and the count; the Quarto document receives
            # them as numbers (Build-PartnerCertificate.ps1 declares [int]) and the report stores
            # them as given (reports/Partner-Certificate/_setup.qmd).
            startYear  = 'an int parameter, plain YAML by type'
            endYear    = 'an int parameter, plain YAML by type'
            nPatients  = 'an int parameter, plain YAML by type'
            # dhis2_connection_options() coerces; the parameter is a Nullable[int].
            dhis2Port  = 'a nullable int parameter, plain YAML by type'
            # The rule ids are ints joined into a YAML flow sequence, the only non-scalar form.
            rules      = 'an int list rendered as a YAML flow sequence'
        }
    }

    It 'interpolates no -P string value outside the helper in <Wrapper>' -ForEach @(
        @{ Wrapper = 'Build-PartnerCertificate.ps1' }
        @{ Wrapper = 'Build-PartnerReport.ps1' }
        @{ Wrapper = 'Build-PatientDataReport.ps1' }
        @{ Wrapper = 'Build-ReferenceReport.ps1' }
        @{ Wrapper = 'Build-ValidationReport.ps1' }
    ) {
        $path = Join-Path $script:ScriptsDir $Wrapper
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because "$Wrapper must parse without errors"
        $violations = @($ast.FindAll({
                param($node)
                if ($node -isnot [System.Management.Automation.Language.ExpandableStringExpressionAst]) { return $false }
                $text = $node.Extent.Text
                # A pair built with an interpolated key is the hand-rolled loop Build-QmdParamPairs
                # replaced; no wrapper has a use for that shape now, so its appearance anywhere in
                # the wrappers is the guard's business.
                if ($text -match '^(\$)?["'']\$\([^)]*\):') { return $true }
                if ($text -cnotmatch '^(\$)?["'']([a-z][A-Za-z0-9]*):') { return $false }
                $key = $Matches[2]
                if ($text -match 'Format-QmdParamValue') { return $false }
                return -not $script:TypedSites.ContainsKey($key)
            }, $true) | ForEach-Object { "{0}:{1}: {2}" -f $Wrapper, $_.Extent.StartLineNumber, $_.Extent.Text })
        $violations | Should -BeNullOrEmpty -Because (
            'every interpolated -P value either carries a Format-QmdParamValue call or starts with ' +
            'a key whose value is typed on the YAML side: ' + ($violations -join '; '))
    }

    It 'builds the Reference Report''s -P pairs through Build-QmdParamPairs, like the Partner Report' {
        # Alignment (the wrappers rule): the per-parameter loop that built each pair by hand is
        # gone, and no hand-built pair string of that shape stands anywhere in the wrapper.
        $path = Join-Path $script:ScriptsDir 'Build-ReferenceReport.ps1'
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $loopPairs = @($ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.ExpandableStringExpressionAst] -and
                $node.Extent.Text -eq '"$($kvp.Key):$($kvp.Value)"'
            }, $true))
        $loopPairs | Should -BeNullOrEmpty -Because (
            'the Reference Report builds its parameter pairs through Build-QmdParamPairs, ' +
            'which quotes what must be quoted at one place for every wrapper')
    }
}

Describe 'the Partner Report hands its Boolean toggles to Quarto as plain YAML booleans' {
    BeforeAll {
        # The wrapper runs quarto inline (OrgUnits.Tests.ps1's -Quiet Describe is the pattern):
        # a global stub shadows the real executable so no case can run the real toolchain,
        # and each case mocks the behaviour.
        function global:quarto { param([Parameter(ValueFromRemainingArguments)] $Arguments) }
    }
    AfterAll {
        Remove-Item -Path 'Function:\quarto' -ErrorAction SilentlyContinue
    }
    BeforeEach {
        Mock Import-Module { }
        Mock Resolve-NeoIPCAuth { @{ AuthType = 'None' } }
        Mock Get-NeoIPCDepartments { 'DEPT_A1' }
        Mock Test-QuartoInstallation { }
        Mock Invoke-Rscript { [pscustomobject]@{ Status = 'Success'; ExitCode = 0; Messages = @(); ErrorLines = @() } }
        Mock quarto { $global:LASTEXITCODE = 0 }
    }

    It 'sends the toggles as the plain booleans True and False, the words typed on the YAML side' {
        $partnerReport = Join-Path $script:ScriptsDir 'Build-PartnerReport.ps1'
        $global:LASTEXITCODE = 0
        & $partnerReport '^DEPT_A1$' -Dhis2Hostname 'dhis2.example.org' -IncludeTestData -HideIntroductionTexts `
            -Quiet -OutputDir (Join-Path $TestDrive 'out') -WarningAction SilentlyContinue 6>$null
        # Case matters and -ccontains is case-sensitive: the words 'true'/'false' the wrapper sent
        # before were plain scalars a reader happened to type as booleans, while True/False are the
        # booleans themselves, which is what the render reads the toggle with isTRUE() against.
        Should -Invoke quarto -Times 1 -Exactly -ParameterFilter {
            $Arguments -ccontains 'includeTestData:True' -and $Arguments -ccontains 'includeIntroductionTexts:False'
        }
    }
}
