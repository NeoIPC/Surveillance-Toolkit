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
    a single-quoted YAML scalar, which reads back as the exact text, and it refuses what the -P
    reading cannot take: the four characters its pair pattern does not match over, whose
    arguments Quarto drops without a warning, and the other C0 controls its YAML reader rejects
    with an error that prints the value.

    Booleans and numbers keep their plain form: quoting would hand the render text where it
    expects a boolean or a number, and the cases that pin that pass-through and a Boolean
    arriving as a boolean are preservation guards. The cases that fail without the change are
    the new guard rules, the string cases, the refused characters, and the Boolean wire text:
    the wrappers now build the toggles as real booleans, which arrive as the plain True and
    False where the lowercase words stood, and YAML's core resolver reads either spelling as
    the same boolean. The rest pin behaviour that stood before and are preservation guards.

    The read-back cases parse a pair with powershell-yaml, the reader the toolkit's PowerShell
    tooling uses. A single-quoted scalar carries its exact text by the YAML specification's own
    rule for that form, so the reading does not rest on powershell-yaml's scalar typing; the
    repository's reader-agreement check (scripts/Test-YamlReaderAgreement.ps1) keeps the readers
    the toolkit itself uses in step but does not run Quarto's. Quarto's reader is the js-yaml
    4.1.1 its import map pins under the module specifier "yaml" (src/import_map.json), which
    src/core/yaml.ts reads with load() to parse the -P value; the case comments state that
    reader's behaviour, with line references to the js-yaml 4.1.0 copy bundled in the
    quarto-cli checkout.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/QuartoParamQuoting.Tests.ps1
#>

BeforeAll {
    Import-Module -Name (Join-Path $PSScriptRoot '..') -Force
    Import-Module powershell-yaml -ErrorAction Stop
    $script:ScriptsDir = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..')).Path

    # Quarto splits each -P argument at the first ':' or '=' and reads only what follows as
    # YAML: /^([^=:]+)[=:](.*)$/ in parseMetadataFlagValue() (flags.ts:510 at the pinned
    # quarto-cli), whose second group goes to readYamlFromString() (src/core/yaml.ts).
    # Splitting the same way and parsing the value half is therefore what the render receives:
    # a single-quoted scalar carries its exact text by the YAML specification's rule for that
    # form, while powershell-yaml reproduces the type shifts a plain form suffers: the comment
    # cut, the mapping, the dropped spaces, and the null and number typings. The two engines
    # read this pattern differently where their line handling differs: ECMAScript's line
    # terminators are the line feed, the carriage return, and the separators U+2028 and U+2029,
    # so JavaScript's dot stops at all four while .NET's stops at the line feed alone (probe:
    # the dot matches the carriage return, U+0085, U+2028, and U+2029, and fails only on the
    # line feed, and the $ matches before a final line feed, which JavaScript's matches only at the
    # end). Every character a divergence turns on is one the helper refuses outright (see
    # Format-QmdParamValue), and no allow-listed constant pair carries one, so no pair the
    # wrappers can build reaches a divergence.
    # The control characters the reader upstream refuses are refused by the helper too.
    $script:ReadQuartoParamValue = {
        param([string]$Pair)
        $match = [regex]::Match($Pair, '^([^=:]+)[=:](.*)$')
        if (-not $match.Success) { return [pscustomobject]@{ Dropped = $true } }
        [pscustomobject]@{ Value = (ConvertFrom-Yaml $match.Groups[2].Value) }
    }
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

    It 'refuses the characters the Quarto -P reading cannot take' {
        # Quarto splits the pair at the first colon or equals sign with /^([^=:]+)[=:](.*)$/
        # (flags.ts:510 at the pinned quarto-cli), whose value half stops at line feed, carriage
        # return, U+2028, and U+2029: a pair holding one of the four in its value arrives as
        # nothing. What survives that goes through the js-yaml 4.1.1 the import map pins. It
        # refuses a NUL anywhere in its input before parsing anything ('null byte is not allowed
        # in input') and reads a single-quoted scalar segment by segment, throwing 'expected
        # valid JSON character' on every other C0 control but a tab. The js-yaml 4.1.0 copy
        # bundled in the quarto-cli checkout holds both throws, at js-yaml.js:2395-2398 and
        # :1138; the :1138 throw is reached from readSingleQuotedScalar at :1422. Quarto's
        # error prints the offending line, so the helper refuses these too rather than let
        # them reach the render. A tab passes through quoted: js-yaml admits it, and the pair
        # pattern matches over it.
        { Format-QmdParamValue -Value "first`nsecond" } | Should -Throw
        { Format-QmdParamValue -Value "first`rsecond" } | Should -Throw
        { Format-QmdParamValue -Value ('first' + [string][char]0x2028 + 'second') } | Should -Throw
        { Format-QmdParamValue -Value ('first' + [string][char]0x2029 + 'second') } | Should -Throw
        { Format-QmdParamValue -Value ('first' + [string][char]0x07 + 'second') } | Should -Throw
        # The range ends are sampled as well as the interior: 0x08 closes the block that ends
        # before the tab, and 0x1F closes the block that ends below the space.
        { Format-QmdParamValue -Value ('first' + [string][char]0x08 + 'second') } | Should -Throw
        { Format-QmdParamValue -Value ('first' + [string][char]0x1F + 'second') } | Should -Throw
        { Format-QmdParamValue -Value ('first' + [string][char]0x0B + 'second') } | Should -Throw
        { Format-QmdParamValue -Value ('first' + [string][char]0x1B + 'second') } | Should -Throw
        { Format-QmdParamValue -Value ('first' + [string][char]0x00 + 'second') } | Should -Throw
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
        $bellFailure = $null
        try { Format-QmdParamValue -Name hospitalName -Value ('ward' + [string][char]0x07 + ' A') } catch { $bellFailure = $_ }
        $bellFailure | Should -Not -BeNullOrEmpty -Because 'a control character in the value is refused'
        $bellFailure.Exception.Message | Should -Match 'hospitalName'
        $bellFailure.Exception.Message | Should -Not -Match 'ward'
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
        $pair[1] | Should -BeExactly 'includeTestData:true'
    }

    It 'keeps a number plain, which the reports read as a number' {
        $pair = Build-QmdParamPairs -Values @{ dhis2Port = 443 }
        $pair[0] | Should -BeExactly '-P'
        $pair[1] | Should -BeExactly 'dhis2Port:443'
    }

    It 'skips values that are null, empty, or whitespace' {
        Build-QmdParamPairs -Values @{ a = $null; b = ''; c = ' ' } | Should -HaveCount 0
    }
}

Describe 'the -P pairs as the YAML reader reads them' {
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

Describe 'the report wrappers pass every -P pair typed or through the helper' {
    BeforeAll {
        # The guard reads each wrapper's syntax tree at every '-P' argument — '--execute-param'
        # is the same flag and is read too — and the wrappers pass every argument through an
        # array, so the flag outside one fails: a '-P' constant anywhere outside an argument
        # array fails the file, in data structures as much as in commands, however harmless
        # the surrounding code looks, because a false red is safe and reading context would be
        # more guard code to get wrong. The guard REFUSES OUTRIGHT — refusals 1, 2, 3, 6, and 7 before any pair
        # is classified, refusal 4's parameter-name half while it collects the file's facts,
        # and refusal 4's traced-name half and refusal 5 while it traces a name at a '-P'
        # site: refusal 1,
        # any call of a variable-writing command (Set-, New-, Clear-, or Remove-Variable,
        # and Set-, New-, or Remove-Item on the variable, alias, or function drive),
        # recognized through the command's resolved
        # name so alias, module-qualified spelling, positional or prefixed parameters, and a
        # computed -Name all meet refusal 1 — the guard models no writer at all, because any
        # modelled spelling leaves the next spelling open and a refusal closes the class;
        # refusal 2, a call of Set-Alias, New-Alias, or Import-Alias, which can mint a
        # name the guard's own resolution cannot see, since the guard parses the wrapper
        # and never runs it; refusal 3, any use of the common parameters -OutVariable,
        # -ErrorVariable, -WarningVariable, -InformationVariable, or -PipelineVariable and
        # their two-letter aliases, whatever
        # value they carry, each refused by its name because it writes a variable the guard
        # cannot read; refusal 4, a foreach loop carrying the name of a parameter or of a
        # traced pair variable; refusal 5, a compound assignment to a traced variable, which
        # joins values instead of replacing the pair; refusal 6, pair text interpolated
        # anywhere an argument could carry it to -P; and refusal 7, a function defined
        # under the quoting helper's name in every spelling a call can reach: the
        # definition's name is folded
        # the way the guard's acceptance and trace read call names, so its scope-prefixed
        # and module-qualified spellings are refused as the bare one is; a name prefixed by
        # a numeric scope, by using:, or by an unknown prefix binds no call the guard
        # accepts, so no definition under such a name shadows the helper. Such a body binds
        # ahead of the module's and can ship whatever the pair carries to -P — a shadow
        # dot-sourced in from another file is beyond a guard that reads one file. A route that
        # writes a name either meets refusal 1 to 5 above or stands beyond refusal and trace
        # below — it is never traced. What it
        # TRACES: a bare variable after '-P', to every assignment and tuple assignment of
        # that name in the file, each write having to end in the helper pair, a function-local
        # write to the same name included — a write by a variable-writing command meets
        # refusal 1, not the trace; and each
        # pair string, accepted when it is exactly one call to Format-QmdParamValue — a
        # qualified spelling is read by the name after its backslash — filling one
        # lower camel case key,
        # when the 'rules' key carries the flow sequence in its pinned shape over a Rules
        # parameter declared in its pinned type and assigned nowhere, or when a typed site
        # carries exactly the parameter bound to its key, declared in that key's pinned type
        # and assigned nowhere else in the file. A wholly constant pair text is a literal the
        # sweep does not read; it carries no run-time data, and at
        # a '-P' site the allow-list below is what admits it. The sweep itself reads one
        # form: pair text that stands interpolated. Text built by -f, [string]::Format(),
        # -join, or + is not interpolated — at a '-P' site such a value is refused as no
        # statically visible string, and away from one the sweep does not reach it. The
        # read stops where a fact stops standing as text: a command name it cannot resolve,
        # a path or name built at run time, and a string evaluation are beyond refusal and
        # trace alike. Seven write routes stay open the same way, each recorded by an
        # accepting probe in the last Context of this Describe: 1 a write to the Function
        # or Alias drive by variable syntax (${function:Format-QmdParamValue} = …,
        # ${alias:Format-QmdParamValue} = …), which shadows a helper without standing as a
        # definition, and a call of a variable-writing command through ${function:…} and
        # the call operator, 2 a write through the explicit Variable provider
        # ($variable:pair = …), 3 a typed assignment ([string]$pair = …), 4 a writer no
        # name rule covers (Tee-Object -Variable, a member write through
        # (Get-Variable pair).Value or a [ref], the session-state variable API), 5 an item
        # command on a path the drive test does not read — one carrying no drive, or one
        # spelled with the qualified provider name
        # (Microsoft.PowerShell.Core\Variable::pair), 6 pair text or flag assembled for a
        # '-P' site at run time, and 7 a pair text a later write replaces — an element
        # write or a -replace over an argument array already holding readable pairs. None
        # is used in the wrappers;
        # the Describe 'the wrappers ship every -P string value quoted' runs each wrapper
        # for real and holds the property there stands:
        # every -P string value a wrapper ships arrives quoted at the render boundary, by
        # whatever route produced it.
        $script:TypedSites = @{
            # The Partner Certificate prints the years and the count; the Quarto document receives
            # them as numbers (Build-PartnerCertificate.ps1 declares [int]) and the report stores
            # them as given (reports/Partner-Certificate/_setup.qmd). Each key stands for exactly
            # one parameter; any other value at that site would hand text to a place the YAML
            # side types.
            startYear  = 'StartYear'
            endYear    = 'EndYear'
            # The wrapper parameter's name differs from the key it sends.
            nPatients  = 'NumberOfPatients'
            # dhis2_connection_options() coerces; the parameter is a Nullable[int].
            dhis2Port  = 'Dhis2Port'
        }
        # The declared types each typed site's parameter may carry, in the lowercase
        # TypeName.Name spelling a TypeConstraintAst presents (an unconstrained parameter
        # carries no constraint at all and never passes). The list pins what the wrappers
        # declare today; widening it is a deliberate act, like every other list here.
        $script:TypedSiteTypes = @{
            startYear = @('int')
            endYear   = @('int')
            nPatients = @('int')
            dhis2Port = @('nullable[int]')
        }
        # The declared types the rules key's parameter may carry: the join the site pins is
        # read off the parameter the wrappers declare [int[]].
        $script:RulesTypes = @('int[]')
        # The pair the wrappers pass outright; the YAML core resolver types these words, and
        # only these exact constant strings are allowed at a -P site.
        $script:ConstantPairs = @('includeTestData:true', 'includeUnusedValidationExceptions:true')

        # The parts of an expandable string: its literal gaps around the interpolations, in
        # source order. NestedExpressions lists the interpolations; the gaps are what is left
        # of the string's body. A here-string's body begins after the line break behind the
        # opening delimiter and ends before the two characters that close it.
        $script:ReadStringGaps = {
            param($Str)
            $text = $Str.Extent.Text
            if ($text.StartsWith('@')) {
                $firstBreak = $text.IndexOf("`n", 2)
                $inner = $text.Substring($firstBreak + 1, $text.Length - $firstBreak - 3)
                # The body ends at the line break before the closing delimiter: that break is
                # the delimiter's own, not text the string carries.
                if ($inner.EndsWith("`r`n")) {
                    $inner = $inner.Substring(0, $inner.Length - 2)
                }
                elseif ($inner.EndsWith("`n")) {
                    $inner = $inner.Substring(0, $inner.Length - 1)
                }
                $base = $Str.Extent.StartOffset + $firstBreak + 1
            }
            else {
                $inner = $text.Substring(1, $text.Length - 2)
                $base = $Str.Extent.StartOffset + 1
            }
            $nested = @($Str.NestedExpressions | Sort-Object { $_.Extent.StartOffset })
            $gaps = @()
            $pos = 0
            foreach ($n in $nested) {
                $rel = $n.Extent.StartOffset - $base
                $gaps += $inner.Substring($pos, $rel - $pos)
                $pos = $n.Extent.EndOffset - $base
            }
            $gaps += $inner.Substring($pos)
            , @($nested, $gaps)
        }

        # Whether the interpolation is exactly one call to the helper: the $( ) holds a single
        # pipeline, that pipeline a single command, and that command's name is
        # Format-QmdParamValue or its module-qualified spelling — the leaf after the backslash
        # names the same command. A call embedded in a condition or run through anything else
        # inside the interpolation could ship text that never met the helper.
        $script:IsHelperCallSub = {
            param($Node)
            if ($Node -isnot [System.Management.Automation.Language.SubExpressionAst]) { return $false }
            $pipelines = @($Node.SubExpression.Statements)
            if ($pipelines.Count -ne 1 -or
                $pipelines[0] -isnot [System.Management.Automation.Language.PipelineAst]) { return $false }
            $commands = @($pipelines[0].PipelineElements)
            if ($commands.Count -ne 1) { return $false }
            $cmd = $commands[0]
            if ($cmd -is [System.Management.Automation.Language.CommandExpressionAst]) {
                $cmd = $cmd.Expression
            }
            return ($cmd -is [System.Management.Automation.Language.CommandAst] -and
                $cmd.CommandElements.Count -gt 0 -and
                $cmd.CommandElements[0] -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                $cmd.CommandElements[0].Value -imatch '(^|\\)Format-QmdParamValue$')
        }

        # Every name comparison in the guard reads a variable's name through this. A scope
        # prefix names the very variable a bare name reads at a script's top level, so a read
        # under a scope prefix must not evade the trace. The scope flags decide: [string]
        # VariablePath keeps the prefix ('script:pair'), so does UserPath, and UnqualifiedPath
        # is empty for every path on this parser (PowerShell 7.7.1). Global, Script, Local, and
        # Private are the prefixes PowerShell binds to variable scopes; a provider name keeps
        # its full text, which no bare name equals — env:pair is a different variable, but
        # $variable:pair is the very variable a bare name reads, and its prefixed text never
        # equals the traced name: a write through it is beyond the trace, one of the
        # write routes the file's documentation names.
        $script:VariableTraceName = {
            param($Path)
            if ($Path.IsGlobal -or $Path.IsScript -or $Path.IsLocal -or $Path.IsPrivate) {
                $Path.UserPath -replace '^[^:]+:', ''
            } else {
                [string]$Path
            }
        }

        # The commands that write a variable by name, the item commands, and the commands that
        # define aliases. A call of any of them under a command name the read resolves fails
        # the file outright — under route 1 of the file's documentation the name no longer
        # stands as one, and the last Context records that acceptance (the item commands only
        # when a path reads as the variable, alias, or function drive — those drives hold the
        # variables and the commands a later call resolves; the wrappers create and delete
        # files through them; the alias-defining commands for
        # any target, since a name they mint the guard cannot resolve is a write it cannot
        # read): the guard traces no writer, so no spelling, bound name, or computed name of
        # one can become the next missed case. Resolution follows the alias table through each
        # alias's definition and reads the name after the backslash of a module-qualified
        # spelling; it matches names and never resolves modules, so a qualified spelling no
        # module exports is refused too, which errs safe. The table is seeded with the aliases
        # PowerShell on Windows binds to these commands (SeededWriterAliases), so a host that
        # defines fewer reads the same file the same way. The match is with the command alone,
        # never the parameters it is given.
        # Command names themselves take no prefix abbreviation: the command resolver binds an
        # unknown prefix to no command (observed: Set-Va and Get-Co fail as
        # CommandNotFoundException), so an exact name or alias is every spelling there is.
        $script:VariableWriterNames = @{
            'set-variable' = 'variable'
            'new-variable' = 'variable'
            'clear-variable' = 'variable'
            'remove-variable' = 'variable'
            'set-item' = 'item'
            'new-item' = 'item'
            'remove-item' = 'item'
            'set-alias' = 'aliasdef'
            'new-alias' = 'aliasdef'
            'import-alias' = 'aliasdef'
        }
        # The aliases PowerShell on Windows binds to these commands, held so the read resolves
        # these names the same wherever it runs: pwsh on Linux binds no rm and no rmdir, while
        # the same wrapper text deletes the pair through them on Windows.
        $script:SeededWriterAliases = @{
            'set' = 'set-variable'
            'sv' = 'set-variable'
            'nv' = 'new-variable'
            'rv' = 'remove-variable'
            'clv' = 'clear-variable'
            'si' = 'set-item'
            'ni' = 'new-item'
            'ri' = 'remove-item'
            'rm' = 'remove-item'
            'del' = 'remove-item'
            'erase' = 'remove-item'
            'rd' = 'remove-item'
            'rmdir' = 'remove-item'
            'sal' = 'set-alias'
            'nal' = 'new-alias'
            'ipal' = 'import-alias'
        }
        $script:AliasHops = @{}
        foreach ($alias in Get-Alias) {
            $script:AliasHops[$alias.Name.ToLowerInvariant()] = $alias.Definition.ToLowerInvariant()
        }
        # The seed overwrites a host alias of the same name: a profile that rebinds one of
        # these elsewhere must not make one file read green on that machine and red on
        # another.
        foreach ($seed in $script:SeededWriterAliases.GetEnumerator()) {
            $script:AliasHops[$seed.Key] = $seed.Value
        }
        # 'variable' for a name resolving to a variable-writing command, 'item' for one
        # resolving to an item command, $null for every other command — including a name the
        # guard cannot resolve, whose write the pair-text sweep still reaches.
        $script:ResolveWriterKind = {
            param([string]$Text)
            $name = $Text.ToLowerInvariant()
            if ($name.Contains('\')) { $name = $name.Substring($name.LastIndexOf('\') + 1) }
            for ($hop = 0; $hop -lt 8; $hop++) {
                if ($script:VariableWriterNames.ContainsKey($name)) {
                    return $script:VariableWriterNames[$name]
                }
                if (-not $script:AliasHops.ContainsKey($name)) { return $null }
                $name = $script:AliasHops[$name]
                if ($name.Contains('\')) { $name = $name.Substring($name.LastIndexOf('\') + 1) }
            }
            return $null
        }

        # The common parameters that write a variable, and their two-letter aliases. Any use
        # of one fails the file whatever value it carries: the guard never reads the value to
        # see whether it names a traced pair, so no spelling of a pair name is needed to
        # reach the refusal. The wrappers use none of them. A spelling of two or more letters
        # that a full name begins with meets the refusal whatever the command's parameters
        # are: where no other parameter of the command begins the same way, the binder
        # resolves it to the refused parameter; where one does, the binder resolves it to
        # neither and the call fails outright (probe: -Error on Get-Date is an
        # AmbiguousParameter over -ErrorAction and -ErrorVariable), so no such spelling
        # reaches the write. A single letter is left alone: on a cmdlet or an advanced
        # function no single letter binds uniquely to a variable writer (-p binds ambiguously
        # over -ProgressAction and -PipelineVariable, and -v binds uniquely to -Verbose, which
        # writes nothing); '-P', the guarded flag itself, is one.
        $script:CommonVariableParameterNames = @(
            'outvariable'
            'errorvariable'
            'warningvariable'
            'informationvariable'
            'pipelinevariable'
        )
        $script:CommonVariableParameterAliases = @('ov', 'ev', 'wv', 'iv', 'pv')
        $script:IsCommonVariableWriteParameter = {
            param([string]$ParameterName)
            $name = $ParameterName.ToLowerInvariant()
            if ($script:CommonVariableParameterAliases -contains $name) { return $true }
            if ($name.Length -lt 2) { return $false }
            foreach ($full in $script:CommonVariableParameterNames) {
                if ($full.StartsWith($name)) { return $true }
            }
            return $false
        }

        # Whether the node is exactly one reference to the named parameter: a bare variable, or
        # $( ) whose single pipeline carries exactly that variable and nothing else — no
        # operator, member access, or command around it. Both names are read through
        # $script:VariableTraceName, which holds the bare name of a VariableExpressionAst and of
        # a ParameterAst.Name alike and folds a scope prefix onto it.
        $script:IsPlainVariableReference = {
            param($Node, [string]$ParamName)
            $var = $null
            if ($Node -is [System.Management.Automation.Language.VariableExpressionAst]) {
                $var = $Node
            }
            elseif ($Node -is [System.Management.Automation.Language.SubExpressionAst]) {
                $pipelines = @($Node.SubExpression.Statements)
                if ($pipelines.Count -ne 1 -or
                    $pipelines[0] -isnot [System.Management.Automation.Language.PipelineAst]) { return $false }
                $elements = @($pipelines[0].PipelineElements)
                if ($elements.Count -ne 1) { return $false }
                $element = $elements[0]
                if ($element -is [System.Management.Automation.Language.CommandExpressionAst]) {
                    $element = $element.Expression
                }
            if ($element -isnot [System.Management.Automation.Language.VariableExpressionAst]) { return $false }
            $var = $element
            }
            else { return $false }
            return (& $script:VariableTraceName $var.VariablePath) -ieq $ParamName
        }

        # Whether the interpolation is the rules flow sequence's one pinned interior: $( )
        # holding the single expression $Rules -join ',' — the parameter named Rules, the join
        # operator, and a single-quoted comma — and nothing else. The brackets are read in the
        # key's literal gaps; a different joiner, another variable, or any other content could
        # hand text a flow sequence cannot hold.
        $script:IsRulesJoinSub = {
            param($Node)
            if ($Node -isnot [System.Management.Automation.Language.SubExpressionAst]) { return $false }
            $pipelines = @($Node.SubExpression.Statements)
            if ($pipelines.Count -ne 1 -or
                $pipelines[0] -isnot [System.Management.Automation.Language.PipelineAst]) { return $false }
            $elements = @($pipelines[0].PipelineElements)
            if ($elements.Count -ne 1 -or
                $elements[0] -isnot [System.Management.Automation.Language.CommandExpressionAst]) { return $false }
            $join = $elements[0].Expression
            return ($join -is [System.Management.Automation.Language.BinaryExpressionAst] -and
                $join.Operator -eq [System.Management.Automation.Language.TokenKind]::Join -and
                $join.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
                (& $script:VariableTraceName $join.Left.VariablePath) -ieq 'Rules' -and
                $join.Right -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                $join.Right.Extent.Text -ceq "','")
        }

        # Whether the string is a helper pair: exactly one interpolation, preceded by a lower-
        # camelCase key and a colon and followed by nothing, that interpolation being exactly
        # one call to Format-QmdParamValue. $null when it is, a reason when it is not.
        $script:ReadHelperPair = {
            param($Str)
            $nestedAndGaps = & $script:ReadStringGaps $Str
            $nested = $nestedAndGaps[0]
            $gaps = $nestedAndGaps[1]
            if ($nested.Count -ne 1 -or $gaps[0] -cnotmatch '^[a-z][A-Za-z0-9]*:$' -or
                $gaps[1] -cne '' -or -not (& $script:IsHelperCallSub $nested[0])) {
                return "'$($Str.Extent.Text)' is not one call to Format-QmdParamValue filling one lower-camelCase key"
            }
            return $null
        }

        # Classify one -P pair string: $null when it is a helper pair, the rules flow sequence
        # in its pinned bracketed shape over a Rules parameter the file declares in its pinned
        # type and never assigns, or a typed site carrying exactly the parameter bound to its
        # key, declared in that key's pinned type and never assigned elsewhere in the file; a
        # reason when it is none of those. $ParamTypes maps each parameter of the scanned
        # file's param block to its declared constraint's lowercase TypeName.Name ($null for
        # an unconstrained parameter); $AssignedNames lists the names the file's assignments
        # write.
        $script:ClassifyPairString = {
            param($Str, $ParamTypes, $AssignedNames)
            $text = $Str.Extent.Text
            $helperReason = & $script:ReadHelperPair $Str
            if ($null -eq $helperReason) { return $null }
            $nestedAndGaps = & $script:ReadStringGaps $Str
            $nested = $nestedAndGaps[0]
            $gaps = $nestedAndGaps[1]
            if ($nested.Count -eq 1) {
                if ($gaps[0] -ceq 'rules:[' -and $gaps[1] -ceq ']' -and
                    (& $script:IsRulesJoinSub $nested[0])) {
                    # The join reads the Rules parameter: only the declared type pins what the
                    # sequence can hold, and any assignment in the file could have handed that
                    # name text since the parameter block.
                    if ($ParamTypes.ContainsKey('Rules') -and $script:RulesTypes -ccontains $ParamTypes['Rules'] -and
                        $AssignedNames -notcontains 'Rules') {
                        return $null
                    }
                    return "the rules site needs its Rules parameter declared as $($script:RulesTypes -join ' or ') and assigned nowhere in the file"
                }
                if ($gaps[0] -ceq 'rules:[') {
                    return "the 'rules' pair does not carry the Rules parameter joined by ',' in its pinned shape"
                }
                if ($gaps[0] -cmatch '^([a-z][A-Za-z0-9]*):$') {
                    $key = $Matches[1]
                    # The pinned keys are the wrappers' own spelling; -ccontains because a
                    # PowerShell hashtable looks its keys up case-insensitively.
                    if (@($script:TypedSites.Keys) -ccontains $key) {
                        $pname = $script:TypedSites[$key]
                        if ($gaps[1] -ceq '' -and (& $script:IsPlainVariableReference $nested[0] $pname)) {
                            # A bare name only carries what its declaration and the file's own
                            # writes allow: a parameter unconstrained, declared as text, or
                            # assigned later could hold exactly the free text the typed site
                            # would hand unquoted.
                            if ($ParamTypes.ContainsKey($pname) -and
                                $script:TypedSiteTypes[$key] -ccontains $ParamTypes[$pname] -and
                                $AssignedNames -notcontains $pname) {
                                return $null
                            }
                            return "the typed site '$key' does not carry its '$pname' parameter in its declared, never-assigned shape"
                        }
                        return "the typed site '$key' carries more than the '$pname' parameter bound to it"
                    }
                    return "'$text' hands a string value to -P without Format-QmdParamValue"
                }
            }
            return "'$text' is not one of the accepted -P pair shapes"
        }

        # Trace the variable at a '-P' site that passes the pair as a bare variable: every write
        # to the name in the file must carry the helper pair. Plain assignments and tuple
        # assignments are collected, compound ones refused; a foreach loop binding the name is
        # refused outright. Variable-writing commands are not modelled as writers here: a
        # call of one under a command name the read resolves fails the file in
        # ReadQuartoParamViolations before this trace runs; under route 1 of the file's
        # documentation the name no longer stands as one, and the last Context records
        # that acceptance. A write the static read cannot see (a string evaluation,
        # reflection, or a write through routes 1 to 5) is beyond its reach — a common
        # parameter that writes a variable is refused before the trace runs — and the sweep of
        # expandable strings catches interpolated pair text of the lower camel case class
        # these rules use; uninterpolated pair text, and a pair beside a '-P' flag assembled
        # at run time, is not caught.
        $script:TracePairVariable = {
            param($Node, $Ast)
            $name = & $script:VariableTraceName $Node.VariablePath
            $writes = @()
            foreach ($assignment in $Ast.FindAll({ param($x)
                $x -is [System.Management.Automation.Language.AssignmentStatementAst]
            }, $true)) {
                if ($assignment.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
                    (& $script:VariableTraceName $assignment.Left.VariablePath) -ieq $name) {
                    # A compound assignment keeps what the name held and joins the assigned
                    # value to it: classifying only the right side would read a pair
                    # concatenated after other text as the pair itself.
                    if ($assignment.Operator -ne [System.Management.Automation.Language.TokenKind]::Equals) {
                        return "'$name' is written by a compound assignment at line $($assignment.Extent.StartLineNumber), which joins values instead of replacing the pair"
                    }
                    $writes += @{ Line = $assignment.Extent.StartLineNumber; Value = $assignment.Right }
                    continue
                }
                if ($assignment.Left -is [System.Management.Automation.Language.ArrayLiteralAst]) {
                    $right = $assignment.Right
                    if ($right -is [System.Management.Automation.Language.CommandExpressionAst]) {
                        $right = $right.Expression
                    }
                    $targets = @($assignment.Left.Elements)
                    for ($i = 0; $i -lt $targets.Count; $i++) {
                        if ($targets[$i] -is [System.Management.Automation.Language.VariableExpressionAst] -and
                            (& $script:VariableTraceName $targets[$i].VariablePath) -ieq $name) {
                            if ($assignment.Operator -ne [System.Management.Automation.Language.TokenKind]::Equals) {
                                return "'$name' is written by a compound assignment at line $($assignment.Extent.StartLineNumber), which joins values instead of replacing the pair"
                            }
                            $value = $null
                            if ($right -is [System.Management.Automation.Language.ArrayLiteralAst]) {
                                $values = @($right.Elements)
                                if ($i -lt $values.Count) { $value = $values[$i] }
                            }
                            $writes += @{ Line = $assignment.Extent.StartLineNumber; Value = $value }
                        }
                    }
                }
            }
            # A foreach loop variable is a write the classifier cannot read a pair off: the
            # loop runs the name against any value, so no '-P' site may pass a name a foreach
            # binds this way. The parallel form is no gap at this parser: foreach -Parallel
            # reserves its keyword for future use, and the statement fails to parse (error id
            # KeywordParameterReservedForFutureUse), so nothing reaches here unexamined.
            foreach ($loop in $Ast.FindAll({ param($x)
                $x -is [System.Management.Automation.Language.ForEachStatementAst]
            }, $true)) {
                if ($loop.Variable -is [System.Management.Automation.Language.VariableExpressionAst] -and
                    (& $script:VariableTraceName $loop.Variable.VariablePath) -ieq $name) {
                    return "'$name' is bound as a foreach loop variable at $($loop.Extent.StartLineNumber)"
                }
            }
            if ($writes.Count -eq 0) {
                return "the variable '$name' passed after -P has no assignment in the wrapper"
            }
            foreach ($write in $writes) {
                $reason = & $script:ClassifyAssignment $write.Value
                if ($null -ne $reason) {
                    return "'$name' is not assigned a helper pair at $($write.Line): $reason"
                }
            }
            return $null
        }

        # The assigned value of a traced -P variable: it must end in the helper pair. PowerShell
        # aggregates the output of every statement of an assigned block into the value, so a
        # block may carry the pair only after statements that assign without emitting;
        # parentheses, $( ), statement blocks, and pipelines are followed to their last
        # pipeline, and an if statement is classified clause by clause, its else clause
        # included — its condition emits nothing into the assignment (observed). A carrier that
        # ends in no pipeline assigns nothing.
        $script:ClassifyAssignment = {
            param($Expression)
            if ($Expression -is [System.Management.Automation.Language.ParenExpressionAst]) {
                return & $script:ClassifyAssignment $Expression.Pipeline
            }
            if ($Expression -is [System.Management.Automation.Language.SubExpressionAst]) {
                return & $script:ClassifyAssignment $Expression.SubExpression
            }
            if ($Expression -is [System.Management.Automation.Language.StatementBlockAst] -or
                $Expression -is [System.Management.Automation.Language.ScriptBlockAst]) {
                $statements = @($Expression.Statements)
                if ($statements.Count -eq 0) {
                    return 'the traced value ends in no pipeline'
                }
                for ($s = 0; $s -lt $statements.Count - 1; $s++) {
                    if ($statements[$s] -isnot [System.Management.Automation.Language.AssignmentStatementAst]) {
                        return 'a statement before the traced pair could emit output into the value'
                    }
                }
                return & $script:ClassifyAssignment $statements[-1]
            }
            if ($Expression -is [System.Management.Automation.Language.PipelineAst]) {
                $elements = @($Expression.PipelineElements)
                if ($elements.Count -eq 0) {
                    return 'the traced value ends in no pipeline'
                }
                return & $script:ClassifyAssignment $elements[-1]
            }
            if ($Expression -is [System.Management.Automation.Language.CommandExpressionAst]) {
                return & $script:ClassifyAssignment $Expression.Expression
            }
            if ($Expression -is [System.Management.Automation.Language.IfStatementAst]) {
                foreach ($clause in $Expression.Clauses) {
                    $reason = & $script:ClassifyAssignment $clause.Item2
                    if ($null -ne $reason) { return $reason }
                }
                if ($Expression.ElseClause) {
                    $reason = & $script:ClassifyAssignment $Expression.ElseClause
                    if ($null -ne $reason) { return $reason }
                }
                return $null
            }
            if ($Expression -isnot [System.Management.Automation.Language.ExpandableStringExpressionAst]) {
                return 'the traced value does not end in a pair built by Format-QmdParamValue'
            }
            $pairReason = & $script:ReadHelperPair $Expression
            if ($null -ne $pairReason) { return $pairReason }
            return $null
        }

        # Every violation in one parsed wrapper: strings shaped like a pair anywhere — of the
        # interpolated-key shape, or of an accepted literal-key shape that does not resolve to
        # one — and '-P' sites whose pair is none of the accepted shapes.
        $script:ReadQuartoParamViolations = {
            param([string]$Path, $Ast)
            $label = Split-Path -Leaf $Path
            $violations = @()
            # A call of a variable-writing command fails the file before anything else is
            # read: the guard models no writer (see ResolveWriterKind), so it cannot get the
            # next spelling, bound name, or computed name wrong. The item commands fail only
            # on a path that reads as the variable, alias, or function drive — those drives
            # hold the variables and the commands a later call resolves, so writing one
            # rebinds a name the wrapper reads; the wrappers create and delete
            # files through them. A path the guard cannot read (a variable, a subexpression)
            # stays beyond the refusal; the sweep of interpolated pair text is a partial
            # standing defence behind it, and uninterpolated text left to the render-boundary
            # Describe; a command name the guard cannot resolve is beyond it too.
            foreach ($call in $Ast.FindAll({ param($x)
                $x -is [System.Management.Automation.Language.CommandAst]
            }, $true)) {
                $commandName = $call.CommandElements[0]
                if ($commandName -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) {
                    continue
                }
                $writerKind = & $script:ResolveWriterKind $commandName.Value
                if ($null -eq $writerKind) { continue }
                if ($writerKind -eq 'variable') {
                    $violations += ('{0}:{1}: a call to the variable-writing command ''{2}''; the guard refuses these outright' -f
                        $label, $call.Extent.StartLineNumber, $commandName.Extent.Text)
                    continue
                }
                if ($writerKind -eq 'aliasdef') {
                    # A name minted here is one the guard's own resolution cannot see, since the
                    # guard parses the wrapper and never runs it: refusing the alias-defining
                    # commands closes that family of spellings with a name match. The wrappers
                    # define no alias.
                    $violations += ('{0}:{1}: a call to the alias-defining command ''{2}''; the guard refuses these outright' -f
                        $label, $call.Extent.StartLineNumber, $commandName.Extent.Text)
                    continue
                }
                $pathCandidates = @()
                $elements = @($call.CommandElements)
                for ($i = 1; $i -lt $elements.Count; $i++) {
                    $element = $elements[$i]
                    if ($element -is [System.Management.Automation.Language.CommandParameterAst]) {
                        # The test takes any parameter whose name begins with p or l —
                        # -Path, -LiteralPath, and every unique-prefix and colon-bound
                        # spelling alike, -Provider: among them. A parameter whose name
                        # begins otherwise is skipped here; a path standing after it is
                        # still read as a positional candidate by the branch below.
                        if ($element.ParameterName -imatch '^(p|l)') {
                            $supplied = $element.Argument
                            if ($supplied -is [System.Management.Automation.Language.StringConstantExpressionAst] -or
                                $supplied -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) {
                                $pathCandidates += $supplied
                            }
                        }
                        continue
                    }
                    if ($element -is [System.Management.Automation.Language.StringConstantExpressionAst] -or
                        $element -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) {
                        $pathCandidates += $element
                    }
                }
                foreach ($candidate in $pathCandidates) {
                    $head = if ($candidate -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                        $candidate.Value
                    } else {
                        (& $script:ReadStringGaps $candidate)[1][0]
                    }
                    if ($head -imatch '^(variable|alias|function):') {
                        $violations += ('{0}:{1}: a call to the item command ''{2}'' on the variable, alias, or function drive; the guard refuses these outright' -f
                            $label, $call.Extent.StartLineNumber, $commandName.Extent.Text)
                        break
                    }
                }
            }
            # A pair string is accepted by the name of the call it holds, so a definition
            # of that helper name is refused (refusal 7), in every spelling a call can
            # reach: the
            # definition's name is folded the way the guard's acceptance and its variable
            # trace read names, a leading scope prefix removed and the part after the last
            # backslash taken, so the scope-prefixed and module-qualified spellings are
            # refused too — their functions are reached by a bare or qualified call ahead
            # of the module's, and their bodies may return whatever the pair then ships to
            # -P unquoted. A name prefixed by a numeric scope, by using:, or by an unknown
            # prefix parses too, but it binds no call the guard accepts — a helper call's
            # name is read only bare or after a backslash — so it shadows nothing. Every
            # other function definition is left alone. A shadow
            # dot-sourced in from another file is beyond a guard that reads one file;
            # the wrappers define no functions.
            foreach ($definition in $Ast.FindAll({ param($x)
                $x -is [System.Management.Automation.Language.FunctionDefinitionAst]
            }, $true)) {
                $shadowName = $definition.Name -ireplace '^(global|script|local|private):', ''
                if ($shadowName.Substring($shadowName.LastIndexOf('\') + 1) -ieq 'Format-QmdParamValue') {
                    $violations += ('{0}:{1}: the function ''{2}'' shadows the quoting helper the guard accepts calls to by name; the guard refuses this outright' -f
                        $label, $definition.Extent.StartLineNumber, $definition.Name)
                }
            }
            # A common parameter that writes a variable fails the file by its name alone,
            # whatever value it carries. The file's own param block declares parameters and is
            # no use of one: declarations are ParameterAst, never CommandParameterAst, so this
            # search finds call sites only.
            foreach ($callParameter in $Ast.FindAll({ param($x)
                $x -is [System.Management.Automation.Language.CommandParameterAst]
            }, $true)) {
                if (& $script:IsCommonVariableWriteParameter $callParameter.ParameterName) {
                    $violations += ('{0}:{1}: the common parameter ''{2}'' writes a variable the guard cannot read; the guard refuses these outright' -f
                        $label, $callParameter.Extent.StartLineNumber, $callParameter.Extent.Text)
                }
            }
            # What the file's param block declares and what its assignments write: the two
            # facts that tell a typed site or the rules join whether the name it carries can
            # hold only what its declared type allows. A param block default is not an
            # assignment statement, so a declared default does not bar its parameter. A
            # parameter's type is its own constraint alone — the type constraint whose parent
            # is the parameter itself, not a type inside an attribute's argument or a
            # default's cast, which constrain no parameter.
            $paramTypes = @{}
            if ($Ast.ParamBlock) {
                foreach ($parameter in $Ast.ParamBlock.Parameters) {
                    $constraint = $parameter.Find({ param($x)
                        $x -is [System.Management.Automation.Language.TypeConstraintAst] -and
                        $x.Parent -is [System.Management.Automation.Language.ParameterAst]
                    }, $true)
                    $paramTypes[$parameter.Name.VariablePath.UserPath] =
                        $(if ($constraint) { $constraint.TypeName.Name.ToLowerInvariant() })
                }
            }
            # A foreach loop binds its variable to whatever the collection holds, a binding
            # no classifier can read a pair off: a loop may not carry a name the file's param
            # block introduced. The traced pair name is refused inside TracePairVariable,
            # where that trace reads it.
            foreach ($loop in $Ast.FindAll({ param($x)
                $x -is [System.Management.Automation.Language.ForEachStatementAst]
            }, $true)) {
                if ($loop.Variable -is [System.Management.Automation.Language.VariableExpressionAst]) {
                    $loopName = & $script:VariableTraceName $loop.Variable.VariablePath
                    if ($paramTypes.Keys -icontains $loopName) {
                        $violations += ('{0}:{1}: a foreach loop binds the parameter name ''{2}''; the guard refuses this outright' -f
                            $label, $loop.Extent.StartLineNumber, $loopName)
                    }
                }
            }
            $assignedNames = @()
            foreach ($assignment in $Ast.FindAll({ param($x)
                $x -is [System.Management.Automation.Language.AssignmentStatementAst]
            }, $true)) {
                if ($assignment.Left -is [System.Management.Automation.Language.VariableExpressionAst]) {
                    $assignedNames += & $script:VariableTraceName $assignment.Left.VariablePath
                }
                elseif ($assignment.Left -is [System.Management.Automation.Language.ArrayLiteralAst]) {
                    foreach ($target in $assignment.Left.Elements) {
                        if ($target -is [System.Management.Automation.Language.VariableExpressionAst]) {
                            $assignedNames += & $script:VariableTraceName $target.VariablePath
                        }
                    }
                }
            }
            $anyString = {
                param($node)
                $node -is [System.Management.Automation.Language.ExpandableStringExpressionAst]
            }
            foreach ($str in $Ast.FindAll($anyString, $true)) {
                $nestedAndGaps = & $script:ReadStringGaps $str
                $nested = $nestedAndGaps[0]
                $gaps = $nestedAndGaps[1]
                if ($nested.Count -gt 0 -and $gaps[0] -eq '' -and $gaps.Count -gt 1 -and
                    $gaps[1].StartsWith(':')) {
                    $violations += ('{0}:{1}: interpolated-key pair shape: {2}' -f
                        $label, $str.Extent.StartLineNumber, $str.Extent.Text)
                }
                # A string that opens like a pair must be one of the accepted shapes even
                # outside a traced -P site: a flag can be built from text at run time, and a
                # pair text sitting in the file is one argument away from reaching -P that no
                # trace would ever visit. The sweep watches keys of the lower camel case
                # class these rules use; a run-time flag paired with text under a key
                # outside the class stands beyond its reach.
                if ($gaps[0] -cmatch '^[a-z][A-Za-z0-9]*:') {
                    $netReason = & $script:ClassifyPairString $str $paramTypes $assignedNames
                    if ($null -ne $netReason) {
                        $violations += ('{0}:{1}: pair-shaped string outside an accepted shape: {2}' -f
                            $label, $str.Extent.StartLineNumber, $netReason)
                    }
                }
            }
            # Quarto's flag parser reads '-P' and '--execute-param' in one case clause and hands
            # either value to parseMetadataFlagValue (src/command/render/flags.ts), so both
            # spellings are read as the same site here.
            $paramFlag = {
                param($node)
                $node -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                ($node.Value -ceq '-P' -or $node.Value -ceq '--execute-param')
            }
            # A bare -P written as a command parameter (quarto render x.qmd -P "pair") is a
            # CommandParameterAst, not a string constant, and the wrappers pass every argument
            # through an array; a flag outside one fails however its pair looks. -P parses to a
            # CommandParameterAst named P; --execute-param stays a string constant element, so
            # only -P needs this branch.
            $bareFlag = {
                param($node)
                $node -is [System.Management.Automation.Language.CommandParameterAst] -and
                $node.ParameterName -ceq 'P'
            }
            foreach ($site in $Ast.FindAll($bareFlag, $true)) {
                $violations += ('{0}:{1}: a -P outside an argument array' -f
                    $label, $site.Extent.StartLineNumber)
            }
            foreach ($site in $Ast.FindAll($paramFlag, $true)) {
                $line = $site.Extent.StartLineNumber
                $array = $site.Parent
                while ($array -and $array -isnot [System.Management.Automation.Language.ArrayLiteralAst]) {
                    $array = $array.Parent
                }
                if (-not $array) {
                    $violations += ('{0}:{1}: a -P outside an argument array' -f $label, $line)
                    continue
                }
                $elements = @($array.Elements)
                $index = [Array]::IndexOf($elements, $site)
                if ($index -lt 0 -or $index -eq $elements.Count - 1) {
                    $violations += ('{0}:{1}: the -P has no statically visible pair after it' -f $label, $line)
                    continue
                }
                $pair = $elements[$index + 1]
                if ($pair -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                    if ($script:ConstantPairs -cnotcontains $pair.Value) {
                        $violations += ('{0}:{1}: constant -P pair not on the allow-list: {2}' -f
                            $label, $line, $pair.Extent.Text)
                    }
                    continue
                }
                if ($pair -is [System.Management.Automation.Language.VariableExpressionAst]) {
                    $reason = & $script:TracePairVariable $pair $Ast
                    if ($null -ne $reason) { $violations += ('{0}:{1}: {2}' -f $label, $line, $reason) }
                    continue
                }
                if ($pair -isnot [System.Management.Automation.Language.ExpandableStringExpressionAst]) {
                    $violations += ('{0}:{1}: the pair after -P is not a statically visible string: {2}' -f
                        $label, $line, $pair.Extent.Text)
                    continue
                }
                $reason = & $script:ClassifyPairString $pair $paramTypes $assignedNames
                if ($null -ne $reason) {
                    $violations += ('{0}:{1}: {2}' -f $label, $line, $reason)
                }
            }
            , $violations
        }
    }

    It 'passes every -P pair from the helper or a typed site in <Wrapper>' -ForEach @(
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
        $violations = & $script:ReadQuartoParamViolations $path $ast
        $violations | Should -BeNullOrEmpty -Because (
            'the wrapper keeps every pair-shaped string within the accepted shapes: a ' +
            'Build-QmdParamPairs or Format-QmdParamValue call, an allow-listed constant, a ' +
            'typed site carrying only its declared parameter, the rules flow sequence, or a ' +
            'variable traced to helper-pair writes: ' + ($violations -join '; '))
    }

    It 'flags the hand-built -P route <Name>' -ForEach @(
        @{
            Name = 'braced key'
            Code = 'param([string]$Key, [string]$Value)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "${Key}:$Value")'
            Writes = 'interpolated-key pair shape'
        }
        @{
            Name = 'a parenthesized concatenation at -P'
            Code = 'param([string]$Value)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', (''hospitalName:'' + $Value))'
            Writes = 'the pair after -P is not a statically visible string'
        }
        @{
            Name = 'format operator'
            Code = 'param([string]$Value)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', (''{0}:{1}'' -f ''hospitalName'', $Value))'
            Writes = 'the pair after -P is not a statically visible string'
        }
        @{
            Name = 'subexpression key'
            Code = 'param([string]$Key, [string]$Value)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "$($Key):$Value")'
            Writes = 'interpolated-key pair shape'
        }
        @{
            Name = 'parenthesis in an interpolated key'
            Code = 'param([string]$Key, [string]$Value)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "$($Key.Substring(1)):$Value")'
            Writes = 'interpolated-key pair shape'
        }
        # The typed branch needs the gap to end at the colon; a digit glued after the key leaves
        # no shape at all and falls to the last-resort text. The startYear rows pin the typed
        # branch itself.
        @{
            Name = 'text glued after a typed key is no pair shape at all'
            Code = 'param([Nullable[int]]$Dhis2Port)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "dhis2Port:4$Dhis2Port")'
            Writes = 'pair-shaped string outside an accepted shape: ''"dhis2Port:4$Dhis2Port"'' is not one of the accepted -P pair shapes'
        }
        @{
            Name = 'subexpression value after a typed key'
            Code = 'param([Nullable[int]]$Dhis2Port, [int[]]$Rules)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "dhis2Port:$($Dhis2Port.Value)")'
            Writes = 'carries more than the ''Dhis2Port'' parameter'
        }
        @{
            Name = 'hand-built quoted value'
            Code = 'param([string]$Value)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "hospitalName:''$($Value)''")'
            Writes = 'pair-shaped string outside an accepted shape: ''"hospitalName:''$($Value)''"'' is not one of the accepted -P pair shapes'
        }
        @{
            Name = 'hand-built pair in an assigned variable'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = if ($Value) { "hospitalName:$Value" }' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'is not assigned a helper pair'
        }
        # 'rules:' without the flow-sequence brackets matches the key regex but is not a typed
        # key, so the unlisted-key rule catches it; the bracketed rules texts are pinned by the
        # two rules rows.
        @{
            Name = 'rules without its brackets reads as an unlisted key'
            Code = 'param([int[]]$Rules)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "rules:$($Rules -join '','')")'
            Writes = 'pair-shaped string outside an accepted shape: ''"rules:$($Rules -join '','')"'' hands a string value to -P without Format-QmdParamValue'
        }
        @{
            Name = 'a string parameter on a typed key'
            Code = 'param([int]$StartYear, [string]$HospitalName)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "startYear:$HospitalName")'
            Writes = 'carries more than the ''StartYear'' parameter'
        }
        @{
            Name = 'helper call inside a condition'
            Code = 'param([string]$Value)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "hospitalName:$(if ($Value) { Format-QmdParamValue -Name hospitalName -Value $Value } else { $Value })")'
            Writes = 'pair-shaped string outside an accepted shape: ''"hospitalName:$(if ($Value) { Format-QmdParamValue -Name hospitalName -Value $Value } else { $Value })"'' hands a string value to -P without Format-QmdParamValue'
        }
        @{
            Name = 'interpolated key in a here-string'
            Code = 'param([string]$Key, [string]$Value)' + "`n" +
                ('$pair = @"' + "`n" + '$($Key):$Value' + "`n" + '"@')
            Writes = 'interpolated-key pair shape'
        }
        @{
            Name = 'the long form --execute-param outside an argument array'
            Code = 'param([string]$Value)' + "`n" +
                'quarto render report.qmd --execute-param "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"'
            Writes = 'a -P outside an argument array'
        }
        @{
            Name = 'rules content other than the joined Rules parameter'
            Code = 'param([int[]]$Rules, [string]$Evil)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "rules:[$($Evil -join '','')]")'
            Writes = 'does not carry the Rules parameter joined'
        }
        @{
            Name = 'a computed value at a typed site'
            Code = 'param([int]$StartYear)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "startYear:$($StartYear + 1)")'
            Writes = 'carries more than the ''StartYear'' parameter'
        }
        @{
            Name = 'a tuple assignment leading with the traced name'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                '$pair, $unused = ''x'', ''y''' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'is not assigned a helper pair'
        }
        @{
            Name = 'Set-Variable overwrites the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set-Variable -Name pair -Value "hospitalName:$Value"' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''Set-Variable'''
        }
        @{
            Name = 'a traced variable no branch assigns a pair to'
            Code = 'param([bool]$TurnedOn)' + "`n" +
                '$pair = if ($TurnedOn) { }' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'is not assigned a helper pair'
        }
        # The trace classifies the written string through ReadHelperPair, whose own reason the
        # file-wide sweep does not emit: this row is the only place the one-call rule's text
        # appears in the suite.
        @{
            Name = 'a traced variable written a pair string that is not one helper call'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value) more"' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'is not one call to Format-QmdParamValue filling one lower-camelCase key'
        }
        @{
            Name = 'a direct quarto call with a bare -P and a traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'quarto render report.qmd -P $pair'
            Writes = 'a -P outside an argument array'
        }
        @{
            Name = 'a statement that can emit output before the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = if ($Value) { Get-Date; "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)" }' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'is not assigned a helper pair'
        }
        @{
            Name = 'a typed key with the wrong case'
            Code = 'param([Nullable[int]]$Dhis2Port)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "dhis2port:$Dhis2Port")'
            Writes = 'pair-shaped string outside an accepted shape: ''"dhis2port:$Dhis2Port"'' hands a string value to -P without Format-QmdParamValue'
        }
        @{
            Name = 'a Set-Variable in colon form overwrites the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set-Variable -Name:pair -Value "hospitalName:$Value"' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''Set-Variable'''
        }
        @{
            Name = 'a New-Variable overwrites the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'New-Variable -Name pair -Value "hospitalName:$Value" -Force' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''New-Variable'''
        }
        @{
            Name = 'a foreach loop binds the traced variable'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'foreach ($pair in @("hospitalName:$Value")) { $pair }' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = '''pair'' is bound as a foreach loop variable'
        }
        @{
            Name = 'a Set-Variable with an option before the name overwrites the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set-Variable -Scope script pair "hospitalName:$Value"' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''Set-Variable'''
        }
        @{
            Name = 'a typed key whose parameter is declared a string'
            Code = 'param([string]$StartYear)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "startYear:$StartYear")'
            Writes = 'does not carry its ''StartYear'' parameter'
        }
        @{
            Name = 'a typed key whose parameter is unconstrained'
            Code = 'param($StartYear)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "startYear:$StartYear")'
            Writes = 'does not carry its ''StartYear'' parameter'
        }
        @{
            Name = 'a typed key whose parameter the file assigns elsewhere'
            Code = 'param([int]$StartYear)' + "`n" +
                '$StartYear = 2024' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "startYear:$StartYear")'
            Writes = 'does not carry its ''StartYear'' parameter'
        }
        @{
            Name = 'the rules key whose parameter is declared a string array'
            Code = 'param([string[]]$Rules)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "rules:[$($Rules -join '','')]")'
            Writes = 'the rules site needs its Rules parameter declared'
        }
        @{
            Name = 'the rules key whose parameter the file assigns elsewhere'
            Code = 'param([int[]]$Rules)' + "`n" +
                '$Rules = 1, 2' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "rules:[$($Rules -join '','')]")'
            Writes = 'the rules site needs its Rules parameter declared'
        }
        @{
            Name = 'a compound assignment adds to the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                '$pair += "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'written by a compound assignment'
        }
        @{
            Name = 'a -P flag built at run time with a hand-built pair beside it'
            Code = 'param([string]$Value)' + "`n" +
                '$flag = ''-'' + ''P''' + "`n" +
                '$pair = "hospitalName:$Value"' + "`n" +
                'quarto render report.qmd $flag $pair'
            Writes = 'pair-shaped string outside an accepted shape: ''"hospitalName:$Value"'' hands a string value to -P without Format-QmdParamValue'
        }
        @{
            Name = 'a module-qualified Set-Variable overwrites the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Microsoft.PowerShell.Utility\Set-Variable -Name pair -Value "hospitalName:$Value"' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''Microsoft.PowerShell.Utility\Set-Variable'''
        }
        @{
            Name = 'a typed key whose parameter a Set-Variable call names'
            Code = 'param([Nullable[int]]$Dhis2Port)' + "`n" +
                'Set-Variable -Name Dhis2Port -Value 4' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "dhis2Port:$Dhis2Port")'
            Writes = 'variable-writing command ''Set-Variable'''
        }
        @{
            Name = 'a constant pair outside the allow-list'
            Code = 'param([bool]$Flag)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', ''notListed:True'')'
            Writes = 'constant -P pair not on the allow-list'
        }
        @{
            Name = 'a -P with no pair after it in the array'
            Code = 'param([string]$Value)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'')'
            Writes = 'the -P has no statically visible pair after it'
        }
        @{
            Name = 'a scope-qualified write hand-builds the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                '$script:pair = "h" + ":" + $Value' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'is not assigned a helper pair'
        }
        @{
            Name = 'a scope-qualified Set-Variable overwrites the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set-Variable -Name script:pair -Value 7' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''Set-Variable'''
        }
        @{
            Name = 'a foreach loop binds the traced name under a scope'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'foreach ($script:pair in 1, 2) { }' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = '''pair'' is bound as a foreach loop variable'
        }
        @{
            Name = 'a scope-qualified write assigning the typed site parameter'
            Code = 'param([Nullable[int]]$Dhis2Port)' + "`n" +
                '$script:Dhis2Port = 4' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "dhis2Port:$Dhis2Port")'
            Writes = 'does not carry its ''Dhis2Port'' parameter'
        }
        @{
            Name = 'a bare -P outside an array carrying a helper pair'
            Code = 'param([string]$Value)' + "`n" +
                'quarto render report.qmd -P "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"'
            Writes = 'a -P outside an argument array'
        }
        @{
            Name = 'the long flag as the last element of the array'
            Code = 'param([string]$Value)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''--execute-param'')'
            Writes = 'the -P has no statically visible pair after it'
        }
        @{
            Name = 'a foreach binds the traced name over pair-free values'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'foreach ($pair in 1, 2) { }' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = '''pair'' is bound as a foreach loop variable'
        }
        @{
            Name = 'a tuple assignment with pair-free values'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                '$a, $pair = 1, 2' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'is not assigned a helper pair'
        }
        @{
            Name = 'Set-Variable overwrites the traced pair with a pair-free value'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set-Variable -Name pair -Value 7' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''Set-Variable'''
        }
        @{
            Name = 'a colon-form Set-Variable with a pair-free value'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set-Variable -Name:pair -Value 7' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''Set-Variable'''
        }
        @{
            Name = 'a New-Variable with a pair-free value'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'New-Variable -Name pair -Value 7 -Force' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''New-Variable'''
        }
        @{
            Name = 'a Set-Variable option before the name with a pair-free value'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set-Variable -Scope script pair 7' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''Set-Variable'''
        }
        @{
            Name = 'the Set alias writes any variable'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set other 7' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''Set'''
        }
        @{
            Name = 'Clear-Variable empties the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Clear-Variable pair' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''Clear-Variable'''
        }
        @{
            Name = 'the clv alias empties the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'clv pair' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''clv'''
        }
        @{
            Name = 'Remove-Variable removes the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Remove-Variable pair' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''Remove-Variable'''
        }
        @{
            Name = 'the rv alias removes the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'rv pair' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''rv'''
        }
        @{
            Name = 'Set-Item writes the traced pair on the variable drive'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set-Item variable:pair 7' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''Set-Item'' on the variable, alias, or function drive'
        }
        @{
            Name = 'the si alias writes on the variable drive'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'si variable:pair 7' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''si'' on the variable, alias, or function drive'
        }
        @{
            Name = 'New-Item claims the traced pair on the variable drive'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'New-Item variable:pair -Value 7 -Force' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''New-Item'' on the variable, alias, or function drive'
        }
        @{
            Name = 'Remove-Item deletes the traced pair from the variable drive'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Remove-Item variable:pair' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''Remove-Item'' on the variable, alias, or function drive'
        }
        @{
            Name = 'the rm alias deletes a variable-drive pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'rm variable:pair' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''rm'' on the variable, alias, or function drive'
        }
        @{
            Name = 'the rmdir alias deletes a variable-drive pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'rmdir variable:pair' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''rmdir'' on the variable, alias, or function drive'
        }
        @{
            Name = 'a computed Set-Variable name rewrites the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set-Variable -Name (''{0}'' -f ''pair'') -Value 7' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''Set-Variable'''
        }
        @{
            Name = 'foreach binds the parameter name feeding a typed site'
            Code = 'param([Nullable[int]]$Dhis2Port, [string]$Value)' + "`n" +
                'foreach ($Dhis2Port in 1, 2) { }' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "dhis2Port:$Dhis2Port")'
            Writes = 'foreach loop binds the parameter name ''Dhis2Port'''
        }
        @{
            Name = 'foreach binds the typed-site parameter under a scope'
            Code = 'param([Nullable[int]]$Dhis2Port, [string]$Value)' + "`n" +
                'foreach ($script:Dhis2Port in 1, 2) { }' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "dhis2Port:$Dhis2Port")'
            Writes = 'foreach loop binds the parameter name ''Dhis2Port'''
        }
        @{
            Name = 'an unconstrained typed-site parameter with an int default'
            Code = 'param($StartYear = [int]5)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "startYear:$StartYear")'
            Writes = 'does not carry its ''StartYear'' parameter'
        }
        @{
            Name = 'an unconstrained typed-site parameter with a typed attribute argument'
            Code = 'param([ValidateCount(1, [int]2)]$StartYear)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "startYear:$StartYear")'
            Writes = 'does not carry its ''StartYear'' parameter'
        }
        @{
            Name = 'the -P string standing as a hashtable key'
            Code = '$data = @{ ''-P'' = ''hospitalName:fixed'' }'
            Writes = 'a -P outside an argument array'
        }
        @{
            Name = 'the sv alias writes the traced pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'sv pair 7' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''sv'''
        }
        @{
            Name = 'the nv alias overwrites a variable'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'nv pair 7 -Force' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''nv'''
        }
        @{
            Name = 'the ni alias claims a variable-drive pair'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'ni variable:pair -Value 7 -Force' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''ni'' on the variable, alias, or function drive'
        }
        @{
            Name = 'a module-qualified Set-Variable with a pair-free value'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Microsoft.PowerShell.Utility\Set-Variable -Name pair -Value 7' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'variable-writing command ''Microsoft.PowerShell.Utility\Set-Variable'''
        }
        @{
            Name = 'Set-Item with a unique-prefix path parameter'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set-Item -Pa variable:pair 7' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''Set-Item'' on the variable, alias, or function drive'
        }
        @{
            Name = 'Remove-Item with a unique-prefix LiteralPath parameter'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Remove-Item -LiteralP variable:pair' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''Remove-Item'' on the variable, alias, or function drive'
        }
        @{
            Name = 'Set-Item with a colon-bound Path parameter'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set-Item -Path:variable:pair 7' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''Set-Item'' on the variable, alias, or function drive'
        }
        @{
            Name = 'Set-Item with a colon-bound unique-prefix path parameter'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set-Item -Pa:variable:pair 7' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''Set-Item'' on the variable, alias, or function drive'
        }
        @{
            Name = 'Remove-Item with a colon-bound unique-prefix LiteralPath parameter'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Remove-Item -LiteralP:variable:pair' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''Remove-Item'' on the variable, alias, or function drive'
        }
        @{
            Name = 'Set-Alias mints a name the guard cannot resolve'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Set-Alias wr9x Get-Date' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'alias-defining command ''Set-Alias'''
        }
        @{
            Name = 'New-Alias names a variable writer'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'New-Alias wr9w Set-Variable -Force' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'alias-defining command ''New-Alias'''
        }
        @{
            Name = 'a command writes a variable with -OutVariable'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Get-Date -OutVariable wr9out' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'common parameter ''-OutVariable'''
        }
        @{
            Name = 'a command writes it with the -ov alias'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Get-Date -ov wr9out' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'common parameter ''-ov'''
        }
        @{
            Name = 'a unique-prefix spelling of -OutVariable'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Get-Date -OutVari wr9out' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'common parameter ''-OutVari'''
        }
        @{
            Name = 'a colon-bound -ErrorVariable'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Get-Content x -ErrorVariable:wr9err' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'common parameter ''-ErrorVariable:wr9err'''
        }
        @{
            Name = 'the -PipelineVariable common parameter'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Get-ChildItem . -PipelineVariable wr9pipe' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'common parameter ''-PipelineVariable'''
        }
        @{
            Name = 'the -WarningVariable common parameter'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Get-Date -WarningVariable wr9warn' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'common parameter ''-WarningVariable'''
        }
        @{
            Name = 'the -InformationVariable common parameter'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Get-Date -InformationVariable wr9info' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'common parameter ''-InformationVariable'''
        }
        @{
            Name = 'the -wv alias of -WarningVariable'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Get-Date -wv wr9warn' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'common parameter ''-wv'''
        }
        @{
            Name = 'the -iv alias of -InformationVariable'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Get-Date -iv wr9info' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'common parameter ''-iv'''
        }
        @{
            Name = 'the space-separated form of the -ErrorVariable common parameter'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Get-Date -ErrorVariable wr9err' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'common parameter ''-ErrorVariable'''
        }
        @{
            Name = 'the -ev alias of -ErrorVariable'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Get-Date -ev wr9err' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'common parameter ''-ev'''
        }
        @{
            Name = 'the -pv alias of -PipelineVariable'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Get-Date -pv wr9pipe' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'common parameter ''-pv'''
        }
        @{
            Name = 'Import-Alias mints a name the guard cannot resolve'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'Import-Alias wr9i Get-Date' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'alias-defining command ''Import-Alias'''
        }
        @{
            Name = 'a local function shadows the quoting helper by its name'
            Code = 'param([string]$Value)' + "`n" +
                'function Format-QmdParamValue { param($Name, $Value) $Value }' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'shadows the quoting helper'
        }
        @{
            Name = 'a scope-prefixed definition shadows the quoting helper'
            Code = 'param([string]$Value)' + "`n" +
                'function script:Format-QmdParamValue { param($Name, $Value) $Value }' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'shadows the quoting helper'
        }
        @{
            Name = 'a module-qualified definition shadows the quoting helper'
            Code = 'param([string]$Value)' + "`n" +
                'function NeoIPC-Tools\Format-QmdParamValue { param($Name, $Value) $Value }' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'shadows the quoting helper'
        }
        @{
            Name = 'New-Item mints a function the bare calls bind to'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'New-Item function:Format-QmdParamValue -Value { param($Name, $Value) $Value } -Force' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''New-Item'' on the variable, alias, or function drive'
        }
        @{
            Name = 'New-Item mints an alias the bare calls bind to'
            Code = 'param([string]$Value)' + "`n" +
                '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"' + "`n" +
                'New-Item alias:Format-QmdParamValue -Value ''Get-Date'' -Force' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'item command ''New-Item'' on the variable, alias, or function drive'
        }
        @{
            Name = 'a bare variable after -P that nothing assigns'
            Code = 'param([string]$pair)' + "`n" +
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            Writes = 'passed after -P has no assignment in the wrapper'
        }
    ) {
        param($Name, $Code, $Writes)
        $path = Join-Path $TestDrive ("probe-{0}.ps1" -f $Name -replace '\W', '-')
        [System.IO.File]::WriteAllText($path, $Code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        $violations = & $script:ReadQuartoParamViolations $path $ast
        $violations | Should -Not -BeNullOrEmpty -Because (
            'a hand-built -P value of this shape must fail the guard: ' + $Code)
        $Writes | Should -Not -BeNullOrEmpty -Because 'every row must pin the text its rule emits'
        # The check below proves only that the pinned text stands among the file's violations;
        # a substring match cannot tell which rule emitted it, so the red-first iteration, not
        # this match, is what ties a row to its rule.
        ($violations -join "`n") | Should -Match ([regex]::Escape($Writes)) -Because (
            'the file''s violations must contain the text this row''s rule emits: ' + $Writes)
    }

    It 'accepts a -P pair traced to a variable assigned through the helper' {
        # Build-ValidationReport.ps1 pre-builds its public-base-url pair in a variable; a
        # guard that missed that shape would read the wrapper red, and a guard that accepts
        # any variable would read a hand-built pair green.
        $code = @(
            'param([string]$Url)'
            '$pair = if ($Url) { "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)" }'
            '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
        ) -join "`n"
        $path = Join-Path $TestDrive 'probe-traced.ps1'
        [System.IO.File]::WriteAllText($path, $code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
    }

    It 'accepts a variable assigned the helper pair outright' {
        # The traced assignment may be a plain one, not only a branch of a condition: what the
        # trace classifies is that the value itself is one helper call on one lower camel case
        # key, whatever assignment shape carries it.
        $code = @(
            'param([string]$Url)'
            '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
            '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
        ) -join "`n"
        $path = Join-Path $TestDrive 'probe-traced-plain.ps1'
        [System.IO.File]::WriteAllText($path, $code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
    }

    It 'accepts a traced pair wrapped in parentheses' {
        # The parentheses around an assigned value only carry it; the classification follows
        # them to the helper pair inside.
        $code = @(
            'param([string]$Url)'
            '$pair = ("dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)")'
            '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
        ) -join "`n"
        $path = Join-Path $TestDrive 'probe-traced-paren.ps1'
        [System.IO.File]::WriteAllText($path, $code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
    }

    It 'accepts a typed parameter wrapped in a subexpression at its site' {
        # The typed-site rule follows the name through the $( ) that wraps it: a
        # subexpression around a single parameter carries only that parameter's value, and
        # its declared type still constrains the pair the -P site interpolates.
        $code = @(
            'param([int]$StartYear)'
            '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', "startYear:$($StartYear)")'
        ) -join "`n"
        $path = Join-Path $TestDrive 'probe-typed-subexpression.ps1'
        [System.IO.File]::WriteAllText($path, $code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
    }

    It 'accepts a side effect before the traced pair in a branch' {
        # A branch may run a statement before it ends with the pair only if that statement
        # emits nothing: the block's output aggregates into the assigned value, and $null = 1
        # assigns without emitting, so the pair stays the only value the variable carries.
        $code = @(
            'param([string]$Url)'
            '$pair = if ($Url) { $null = 1; "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)" }'
            '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
        ) -join "`n"
        $path = Join-Path $TestDrive 'probe-traced-sideeffect.ps1'
        [System.IO.File]::WriteAllText($path, $code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
    }

    It 'accepts a helper pair written inside a here-string' {
        # A here-string body ends at the line break before its closing delimiter; the break is
        # part of no gap that could carry pair text, and the interpolation inside a plain
        # (double-quoted) here-string expands like one in a single-line string.
        $code = @(
            'param([string]$Url)'
            '$pair = @"'
            'dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)'
            '"@'
            '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
        ) -join "`n"
        $path = Join-Path $TestDrive 'probe-traced-herestring.ps1'
        [System.IO.File]::WriteAllText($path, $code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
    }

    It 'refuses a Set-Variable call naming another variable outright' {
        # A variable-writing call fails the file on its resolved command, whatever name it
        # binds: a clean wrapper carries no such call to begin with, and the guard models no
        # writer at all, so a call naming another variable is refused rather than traced
        # around. A name the binder might reach by position needs no separate argument any
        # more — the call itself is the refusal.
        $code = @(
            'param([string]$Value)'
            '$pair = "hospitalName:$(Format-QmdParamValue -Name hospitalName -Value $Value)"'
            'Set-Variable -Name other -Value pair'
            '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
        ) -join "`n"
        $path = Join-Path $TestDrive 'probe-setvariable-other-name.ps1'
        [System.IO.File]::WriteAllText($path, $code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        & $script:ReadQuartoParamViolations $path $ast | Should -Not -BeNullOrEmpty
    }

    It 'accepts an if condition that would emit output were it part of the value' {
        # The condition of an if statement is not part of the assigned value even when it
        # would print (observed: $x = if ($(1; 2)) { "a" } leaves "a" alone), so tracing an
        # if-shaped assignment reads the clauses only. This probe pins that observation at
        # the classifier.
        $code = @(
            'param([string]$Url)'
            '$pair = if ($(1; 2)) { "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)" }'
            '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
        ) -join "`n"
        $path = Join-Path $TestDrive 'probe-if-condition-emits.ps1'
        [System.IO.File]::WriteAllText($path, $code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
    }

    It 'builds the Reference Report''s -P pairs through Build-QmdParamPairs, like the Partner Report' {
        # Alignment (the wrappers rule): the per-parameter loop that built each pair by hand is
        # gone and the wrapper goes through the one place that quotes what must be quoted. The
        # call's presence in the syntax tree is the property: removing it or spelling the loop
        # any other way fails this check.
        $path = Join-Path $script:ScriptsDir 'Build-ReferenceReport.ps1'
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'Build-ReferenceReport.ps1 must parse without errors'
        $calls = @($ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.CommandAst] -and
                $node.CommandElements.Count -gt 0 -and
                $node.CommandElements[0] -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                $node.CommandElements[0].Value -ieq 'Build-QmdParamPairs'
            }, $true))
        $calls | Should -Not -BeNullOrEmpty -Because (
            'the Reference Report builds its parameter pairs through Build-QmdParamPairs, ' +
            'which quotes what must be quoted at one place for every wrapper')
    }

    It 'accepts the module-qualified spelling of the helper call' {
        # The guard reads the call's command through its resolved leaf, as it does the
        # variable writers it refuses: a module qualifier names the same command.
        $code = @(
            'param([string]$Value)'
            '$pair = "hospitalName:$(NeoIPC-Tools\Format-QmdParamValue -Name hospitalName -Value $Value)"'
            '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
        ) -join "`n"
        $path = Join-Path $TestDrive 'probe-qualified-helper.ps1'
        [System.IO.File]::WriteAllText($path, $code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
    }

    It 'accepts a New-Item directory call with a dynamic path beside a clean pair' {
        # Every wrapper opens its output directory this way; the Item cmdlets are refused only
        # on a path that reads as the variable, alias, or function drive, and a dynamic path
        # stays the wrappers'
        # own business — a false red here reads all five wrappers red.
        $code = @(
            'param([string]$Url)'
            'New-Item -ItemType Directory -Path $Url -Force | Out-Null'
            '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
            '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
        ) -join "`n"
        $path = Join-Path $TestDrive 'probe-item-dynamic-path.ps1'
        [System.IO.File]::WriteAllText($path, $code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
    }

    It 'accepts a Remove-Item temp-file call with a dynamic path beside a clean pair' {
        # The Partner and Reference Reports pass a dynamic -LiteralPath to Remove-Item to
        # delete their temporary files (Build-PartnerReport.ps1, Build-ReferenceReport.ps1);
        # only a constant path on the variable, alias, or function drive may refuse them.
        $code = @(
            'param([string]$Url)'
            'Remove-Item -LiteralPath $Url -ErrorAction SilentlyContinue'
            '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
            '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
        ) -join "`n"
        $path = Join-Path $TestDrive 'probe-removeitem-dynamic-path.ps1'
        [System.IO.File]::WriteAllText($path, $code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
    }

    It 'accepts Clear and Set-Location, commands whose names touch the writers'' names' {
        # Where its host defines it, Clear resolves to Clear-Host; where none does, the read
        # resolves it to no command: neither way is it a variable writer. Set-Location writes
        # a location, not a variable: matching the resolved command must not sweep these into
        # the refusal.
        $code = @(
            'param([string]$Url)'
            'Set-Location -LiteralPath $Url'
            'Clear'
            '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
            '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
        ) -join "`n"
        $path = Join-Path $TestDrive 'probe-clearhost-setlocation.ps1'
        [System.IO.File]::WriteAllText($path, $code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
    }

    It 'accepts a foreach loop over a name the guard tracks nowhere' {
        # The refusal names a loop variable that is a parameter or a traced pair variable; an
        # unrelated loop name — as every wrapper's site and element loops use — stays free.
        $code = @(
            'param([string]$Url, [string[]]$Sites)'
            'foreach ($site in $Sites) { }'
            '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
            '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
        ) -join "`n"
        $path = Join-Path $TestDrive 'probe-foreach-unrelated.ps1'
        [System.IO.File]::WriteAllText($path, $code + "`n")
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
        & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
    }

    Context 'the write routes the static read leaves open, recorded' {
        # These acceptances record the boundary the guard's documentation names: each route
        # writes a traced name or carries pair text in a form the parse-level read does not
        # reach. They pass today and are meant to fail the day the guard does read such a
        # form, when the documentation here must be updated with it. The property at the
        # render boundary — what the wrappers actually ship — stands in the Describe
        # 'the wrappers ship every -P string value quoted'.
        It 'accepts a variable-writing command called through ${function:} and the call operator' {
            # Refusal 1 reads the command name where it is a string constant; a call through
            # the operator with a ${function:…} name carries a variable element instead,
            # which no refusal or trace visits. (The bare ${function:…} spelling of a command
            # call does not parse at all — the operator is the route.)
            $code = @(
                'param([string]$Url)'
                '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
                '& ${function:Set-Variable} -Name pair -Value ''dhis2PublicBaseUrl:x'''
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            ) -join "`n"
            $path = Join-Path $TestDrive 'probe-open-brace-writer.ps1'
            [System.IO.File]::WriteAllText($path, $code + "`n")
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
            & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
        }

        It 'accepts a helper shadow written to the Function drive by variable syntax' {
            # ${function:Format-QmdParamValue} = … is an assignment whose target is a
            # variable path on the Function drive, not a function definition: the shadow
            # refusal reads definitions, and no name rule reads an assignment to a drive
            # path. At run time it stands in for the helper in every later call, and the
            # ${alias:…} spelling of the same write works the same way.
            $code = @(
                'param([string]$Url)'
                '${function:Format-QmdParamValue} = { param($Name, $Value) $Value }'
                '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            ) -join "`n"
            $path = Join-Path $TestDrive 'probe-open-function-drive-write.ps1'
            [System.IO.File]::WriteAllText($path, $code + "`n")
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
            & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
        }

        It 'accepts a write through the explicit Variable provider' {
            # $variable:pair names the same variable the bare trace reads, but the guard
            # compares the prefixed text, which no bare name equals: the write meets neither
            # the refusal nor the trace.
            $code = @(
                'param([string]$Url)'
                '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
                '$variable:pair = ''dhis2PublicBaseUrl:x'''
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            ) -join "`n"
            $path = Join-Path $TestDrive 'probe-open-provider-write.ps1'
            [System.IO.File]::WriteAllText($path, $code + "`n")
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
            & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
        }

        It 'accepts a typed assignment to a traced name' {
            # The trace collects writes whose target is a bare variable; a [string]-typed
            # target reads as a conversion around one, so the write is not collected and the
            # site stays accepted even though the value never went through the helper.
            $code = @(
                'param([string]$Url)'
                '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
                '[string]$pair = ''dhis2PublicBaseUrl:x'''
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            ) -join "`n"
            $path = Join-Path $TestDrive 'probe-open-typed-write.ps1'
            [System.IO.File]::WriteAllText($path, $code + "`n")
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
            & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
        }

        It 'accepts Tee-Object -Variable minting a traced name' {
            # -Variable is Tee-Object's own parameter, not a common one, and Tee-Object
            # stands nowhere in the writer list: the write is refused by no name rule.
            $code = @(
                'param([string]$Url, [string[]]$Names)'
                '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
                '$Names | Tee-Object -Variable pair'
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            ) -join "`n"
            $path = Join-Path $TestDrive 'probe-open-tee.ps1'
            [System.IO.File]::WriteAllText($path, $code + "`n")
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
            & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
        }

        It 'accepts a write through the variable object''s Value' {
            # (Get-Variable pair).Value is a member assignment, no variable target, and
            # Get-Variable is no writer by name: the trace and the refusals both pass it.
            $code = @(
                'param([string]$Url)'
                '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
                '(Get-Variable pair).Value = ''dhis2PublicBaseUrl:x'''
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            ) -join "`n"
            $path = Join-Path $TestDrive 'probe-open-variable-value.ps1'
            [System.IO.File]::WriteAllText($path, $code + "`n")
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
            & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
        }

        It 'accepts a write through a [ref] of a traced name' {
            # $r.Value = … assigns a member of the holder, not the traced name; the [ref]
            # conversion itself is a read.
            $code = @(
                'param([string]$Url)'
                '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
                '$r = [ref]$pair'
                '$r.Value = ''dhis2PublicBaseUrl:x'''
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            ) -join "`n"
            $path = Join-Path $TestDrive 'probe-open-ref.ps1'
            [System.IO.File]::WriteAllText($path, $code + "`n")
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
            & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
        }

        It 'accepts a write through the session-state variable API' {
            # A method call on the runspace's variable table writes by a runtime string; the
            # guard models calls of names, not method invocations.
            $code = @(
                'param([string]$Url)'
                '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
                '$ExecutionContext.SessionState.PSVariable.Set(''pair'', ''dhis2PublicBaseUrl:x'')'
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            ) -join "`n"
            $path = Join-Path $TestDrive 'probe-open-psvariable.ps1'
            [System.IO.File]::WriteAllText($path, $code + "`n")
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
            & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
        }

        It 'accepts an item command whose path is relative to the variable drive' {
            # The refusal matches a path that reads as the variable, alias, or function drive;
            # .\pair carries no drive and writes one only where the working directory is that
            # drive — the refusal cannot read a working directory.
            $code = @(
                'param([string]$Url)'
                '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
                'Set-Item -Path ''.\pair'' -Value ''dhis2PublicBaseUrl:x'''
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            ) -join "`n"
            $path = Join-Path $TestDrive 'probe-open-relative-item.ps1'
            [System.IO.File]::WriteAllText($path, $code + "`n")
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
            & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
        }

        It 'accepts an item command whose path carries the qualified provider name' {
            # The refusal's drive test reads the head of the path; the fully qualified
            # provider name stands before it, so the path reads as no drive at all and the
            # write to the traced name passes.
            $code = @(
                'param([string]$Url)'
                '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
                'Set-Item ''Microsoft.PowerShell.Core\Variable::pair'' ''dhis2PublicBaseUrl:x'''
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
            ) -join "`n"
            $path = Join-Path $TestDrive 'probe-open-qualified-drive-item.ps1'
            [System.IO.File]::WriteAllText($path, $code + "`n")
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
            & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
        }

        It 'accepts pair text handed to -P by a write to an argument array element' {
            # The array is built with the traced pair, then element three — the '-P'
            # value slot — is replaced with a constant the sweep never reads. The trace
            # follows the pair variable, not the array, so the read cannot reach the
            # replacement.
            $code = @(
                'param([string]$Url)'
                '$pair = "dhis2PublicBaseUrl:$(Format-QmdParamValue -Name dhis2PublicBaseUrl -Value $Url)"'
                '$quartoArgs = @(''render'', ''x.qmd'', ''-P'', $pair)'
                '$quartoArgs[3] = ''dhis2PublicBaseUrl:x'''
                '& quarto @quartoArgs'
            ) -join "`n"
            $path = Join-Path $TestDrive 'probe-open-array-element-write.ps1'
            [System.IO.File]::WriteAllText($path, $code + "`n")
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
            & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
        }

        It 'accepts pair text assembled for a -P flag assembled at run time' {
            # -P never stands as a constant, the flag and the text are joined into the array
            # at run time, and the text is built by -f rather than interpolated: nothing in
            # the static read has a shape to visit here.
            $code = @(
                'param([string]$Url)'
                '$flag = ''-'' + ''P'''
                '$text = ''dhis2PublicBaseUrl:{0}'' -f $Url'
                '$quartoArgs = @(''render'', ''x.qmd'') + @($flag, $text)'
            ) -join "`n"
            $path = Join-Path $TestDrive 'probe-open-runtime-flag.ps1'
            [System.IO.File]::WriteAllText($path, $code + "`n")
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors | Should -BeNullOrEmpty -Because 'the probe must parse'
            & $script:ReadQuartoParamViolations $path $ast | Should -BeNullOrEmpty
        }
    }
}

Describe 'the Partner Report hands its Boolean toggles to Quarto as plain YAML booleans' {
    BeforeAll {
        # Invoke-QuartoRender runs quarto from the module's scope: a global stub shadows the
        # real executable so no case can run the real toolchain, and each case mocks the
        # behaviour in that scope.
        function global:quarto { param([Parameter(ValueFromRemainingArguments)] $Arguments) }
    }
    AfterAll {
        Remove-Item -Path 'Function:\quarto' -ErrorAction SilentlyContinue
        Remove-Variable -Name SentQuartoArgs -Scope Global -ErrorAction SilentlyContinue
    }
    BeforeEach {
        Mock Import-Module { }
        Mock Resolve-NeoIPCAuth { @{ AuthType = 'None' } }
        Mock Get-NeoIPCDepartments { 'DEPT_A1' }
        Mock Test-QuartoInstallation { }
        Mock Invoke-Rscript { [pscustomobject]@{ Status = 'Success'; ExitCode = 0; Messages = @(); ErrorLines = @() } }
        Mock -ModuleName NeoIPC-Tools -CommandName quarto -MockWith {
            $global:LASTEXITCODE = 0
            # The mock body runs in Pester's scope, where $script: reaches the module script
            # rather than the test file; the global list is the one scope both the mock and
            # the assertion below can read.
            $global:SentQuartoArgs += @($Arguments)
        }
        $global:SentQuartoArgs = @()
    }

    It 'hands the toggles to the reader as booleans, not as quoted text' {
        $partnerReport = Join-Path $script:ScriptsDir 'Build-PartnerReport.ps1'
        $global:LASTEXITCODE = 0
        & $partnerReport '^DEPT_A1$' -Dhis2Hostname 'dhis2.example.org' -IncludeTestData -IncludeNonCorePatients `
            -HideIntroductionTexts -Quiet -OutputDir (Join-Path $TestDrive 'out') -WarningAction SilentlyContinue 6>$null
        # The regression this guards is a toggle reaching the render as quoted text, which the
        # report's isTRUE() then reads as false. Both faces of that are pinned: the exact wire
        # text, the lowercase words YAML reads as booleans, and the type the read-back gives
        # each value half the way Quarto does — a pair that came out quoted would fail both.
        $testData = @($global:SentQuartoArgs | Where-Object { $_ -clike 'includeTestData:*' })
        $intro = @($global:SentQuartoArgs | Where-Object { $_ -clike 'includeIntroductionTexts:*' })
        $nonCore = @($global:SentQuartoArgs | Where-Object { $_ -clike 'includeNonCorePatients:*' })
        $testData | Should -HaveCount 1 -Because 'the wrapper sends one -P pair per toggle'
        $intro | Should -HaveCount 1 -Because 'the wrapper sends one -P pair per toggle'
        $nonCore | Should -HaveCount 1 -Because 'the wrapper sends one -P pair per toggle'
        $testData[0] | Should -BeExactly 'includeTestData:true'
        $intro[0] | Should -BeExactly 'includeIntroductionTexts:false'
        $nonCore[0] | Should -BeExactly 'includeNonCorePatients:true'
        $testDataValue = (& $script:ReadQuartoParamValue $testData[0]).Value
        $introValue = (& $script:ReadQuartoParamValue $intro[0]).Value
        $nonCoreValue = (& $script:ReadQuartoParamValue $nonCore[0]).Value
        $testDataValue | Should -BeOfType ([bool]) -Because 'the includeTestData toggle must reach the render as a boolean'
        $testDataValue | Should -BeTrue
        $introValue | Should -BeOfType ([bool]) -Because 'the includeIntroductionTexts toggle must reach the render as a boolean'
        $introValue | Should -BeFalse
        $nonCoreValue | Should -BeOfType ([bool]) -Because 'the includeNonCorePatients toggle must reach the render as a boolean'
        $nonCoreValue | Should -BeTrue
        # All three toggles leave in one render call, not split across two. The filter matches
        # the pair keys; the read-backs above already type the value spellings.
        Should -Invoke -ModuleName NeoIPC-Tools -CommandName quarto -Times 1 -Exactly -ParameterFilter {
            @($Arguments | Where-Object { $_ -clike 'includeTestData:*' }).Count -eq 1 -and
            @($Arguments | Where-Object {
                $_ -clike 'includeTestData:*' -or $_ -clike 'includeIntroductionTexts:*' -or $_ -clike 'includeNonCorePatients:*'
            }).Count -eq 3
        } -Because 'all three toggles belong to the one render call the wrapper makes'
    }
}

Describe 'the wrappers ship every -P string value quoted' {
    # The property on the paths the wrappers run: each string value reaches the render as a
    # single-quoted YAML scalar, so its text survives the reader whatever it carries — a ": "
    # the reader would make a mapping, a " #" it would cut as a comment, a number-like word it
    # would type as a number. The static guard in the Describe 'the report wrappers pass
    # every -P pair typed or through the helper' reads the wrappers' source and is refused
    # or blind to each route that rebinds a name (see its documentation); this Describe holds
    # the property at the render boundary instead: it runs each wrapper for real against a
    # logging stand-in for quarto — the pattern of that Describe's Boolean-toggles case and
    # of ReferenceReportBuilder.Tests.ps1 — and asserts every -P pair the build produced
    # is either a well-formed single-quoted scalar or reads back as a type that needs no
    # quoting: a boolean, a number, or a rules flow sequence of numbers. A wrapper that
    # stopped quoting a string, on any route, goes red
    # here even where the static read stays green.
    BeforeAll {
        # The stand-in logs into the global list itself: Invoke-QuartoRender calls quarto
        # from the module's scope, where a Pester mock of the test does not reach.
        function global:quarto {
            param([Parameter(ValueFromRemainingArguments)] $Arguments)
            $global:QuartoArgsLog += @($Arguments)
            $global:LASTEXITCODE = 0
        }
        function global:Rscript { param([Parameter(ValueFromRemainingArguments)] $Arguments) }
        # A -P pair must arrive quoted unless its value is one of the forms the reader is
        # meant to type: a Boolean, a number, or the rules flow sequence of numbers — a
        # value the reader reads back as text or null, turns into a mapping or a
        # sequence, or cannot parse at all, is a string that had to arrive quoted. The
        # read-back through the reader's own split and YAML rule is what the render
        # receives.
        $script:AssertPairsQuoted = {
            param([string[]]$SentArguments)
            $bad = @()
            for ($i = 0; $i -lt $SentArguments.Count - 1; $i++) {
                # Both spellings of the flag the guard's own read takes.
                if ($SentArguments[$i] -cne '-P' -and $SentArguments[$i] -cne '--execute-param') { continue }
                $pair = $SentArguments[$i + 1]
                $matched = [regex]::Match($pair, '^([^=:]+)[=:](.*)$')
                $key = $matched.Groups[1].Value
                $value = $matched.Groups[2].Value
                # The form the helper ships: a single-quoted YAML scalar, both ends
                # quoted and every inner quote doubled. Text that only ends in an
                # apostrophe is not that form; and a value in this form is still read
                # back below — a broken quoted scalar must not pass unchecked.
                $quotedForm = $value.Length -ge 2 -and $value.StartsWith("'") -and
                    $value.EndsWith("'") -and
                    -not $value.Substring(1, $value.Length - 2).Replace("''", '').Contains("'")
                try {
                    $read = & $script:ReadQuartoParamValue $pair
                }
                catch {
                    $bad += "a pair the reader cannot parse: $pair"
                    continue
                }
                if ($read.Dropped) { $bad += "the reader drops the pair: $pair"; continue }
                if ($quotedForm) { continue }
                if ($key -ceq 'rules' -and $read.Value -is [System.Collections.IEnumerable] -and
                    $read.Value -isnot [string] -and
                    @($read.Value | Where-Object { $_ -isnot [byte] -and $_ -isnot [int] -and
                        $_ -isnot [long] -and $_ -isnot [double] -and
                        $_ -isnot [decimal] }).Count -eq 0) { continue }
                if ($read.Value -is [bool] -or $read.Value -is [byte] -or $read.Value -is [int] -or
                    $read.Value -is [long] -or $read.Value -is [double] -or $read.Value -is [decimal]) {
                    continue
                }
                if ($null -eq $read.Value) { $bad += "an unquoted value the reader takes as null: $pair" }
                elseif ($read.Value -is [string]) { $bad += "an unquoted value that reads back as text: $pair" }
                elseif ($read.Value -is [System.Collections.IDictionary] -or
                    $read.Value -is [System.Collections.IEnumerable]) {
                    $bad += "an unquoted value the reader reads as a mapping or a sequence: $pair"
                }
                else { $bad += "an unquoted value in no form these wrappers type: $pair" }
            }
            , $bad
        }
    }
    AfterAll {
        Remove-Item -Path 'Function:\quarto', 'Function:\Rscript' -ErrorAction SilentlyContinue
        Remove-Variable -Name QuartoArgsLog -Scope Global -ErrorAction SilentlyContinue
    }
    BeforeEach {
        $global:QuartoArgsLog = @()
        Mock Import-Module { }
        Mock Resolve-NeoIPCAuth { @{ AuthType = 'None' } }
    }

    Context 'Build-PartnerCertificate.ps1 in Pass (HospitalName) mode' {
        It 'quotes the hospital name over ": " and " #", the signatory that reads as a number, and the signature path' {
            $certificate = Join-Path $script:ScriptsDir 'Build-PartnerCertificate.ps1'
            $signature = Join-Path $TestDrive 'signature.png'
            [System.IO.File]::WriteAllBytes($signature, [byte[]](1, 2, 3))
            Mock Get-NeoIPCDepartments { 'DEPT_A1' }
            $global:LASTEXITCODE = 0
            & $certificate '2024' $signature -StartYear 2024 -EndYear 2025 -NumberOfPatients 7 `
                -HospitalName 'St Mary: NICU #1' -Quiet -OutputDir (Join-Path $TestDrive 'out') `
                -WarningAction SilentlyContinue 6>$null
            @(& $script:AssertPairsQuoted $global:QuartoArgsLog) | Should -BeNullOrEmpty
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'hospitalName:*' }) |
                Should -BeExactly "hospitalName:'St Mary: NICU #1'"
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'signatory:*' }) |
                Should -BeExactly "signatory:'2024'" -Because 'a number-like word for a string parameter must not arrive as a number'
            $hospitalPair = @($global:QuartoArgsLog | Where-Object { $_ -clike 'hospitalName:*' })
            (& $script:ReadQuartoParamValue $hospitalPair[0]).Value | Should -BeExactly 'St Mary: NICU #1'
        }
    }

    Context 'Build-ValidationReport.ps1' {
        It 'quotes the site code, the scheme that reads as a number, and the path over ": ", " #", and a trailing apostrophe' {
            $validationReport = Join-Path $script:ScriptsDir 'Build-ValidationReport.ps1'
            Mock Get-NeoIPCDepartments { 'DEPT_A1' }
            $global:LASTEXITCODE = 0
            & $validationReport -SiteCodeFilter '^DEPT_A1$' -Dhis2Hostname 'dhis2.example.org' `
                -Dhis2Scheme '2024' -Dhis2Path "/api: x #1'" -Quiet `
                -OutputDir (Join-Path $TestDrive 'out') -WarningAction SilentlyContinue 6>$null
            @(& $script:AssertPairsQuoted $global:QuartoArgsLog) | Should -BeNullOrEmpty
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'departmentFilter:*' }) |
                Should -BeExactly "departmentFilter:'DEPT_A1'"
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'dhis2Scheme:*' }) |
                Should -BeExactly "dhis2Scheme:'2024'"
            # The trailing apostrophe of the value stands doubled before the closing one,
            # the way the YAML rule reads it.
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'dhis2Path:*' }) |
                Should -BeExactly "dhis2Path:'/api: x #1'''"
            (& $script:ReadQuartoParamValue "dhis2Path:'/api: x #1'''").Value |
                Should -BeExactly "/api: x #1'"
        }
    }

    Context 'Build-PatientDataReport.ps1' {
        It 'quotes the patient id over ": " and " #" and the scheme that reads as a number' {
            $patientDataReport = Join-Path $script:ScriptsDir 'Build-PatientDataReport.ps1'
            Mock Invoke-Rscript { [pscustomobject]@{ Status = 'Success'; ExitCode = 0; Messages = @(); ErrorLines = @() } }
            $global:LASTEXITCODE = 0
            & $patientDataReport 'P-001: ward #1' 'DEPT_A1' -Dhis2Hostname 'dhis2.example.org' `
                -Dhis2Scheme '2024' -Quiet -OutputDir (Join-Path $TestDrive 'out') `
                -WarningAction SilentlyContinue 6>$null
            @(& $script:AssertPairsQuoted $global:QuartoArgsLog) | Should -BeNullOrEmpty
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'patientId:*' }) |
                Should -BeExactly "patientId:'P-001: ward #1'"
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'departmentCode:*' }) |
                Should -BeExactly "departmentCode:'DEPT_A1'"
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'dhis2Scheme:*' }) |
                Should -BeExactly "dhis2Scheme:'2024'"
        }
    }

    Context 'Build-ReferenceReport.ps1 online' {
        It 'quotes the exception file over " #", the path over ": ", the scheme that reads as a number, and the period dates' {
            $referenceReport = Join-Path $script:ScriptsDir 'Build-ReferenceReport.ps1'
            # The build refuses a file that is not there, and Windows allows no colon in a file's name.
            $exceptions = (New-Item -ItemType File -Path (Join-Path $TestDrive 'exceptions 1 #2.csv')).FullName
            Mock Invoke-Rscript { [pscustomobject]@{ Status = 'Success'; ExitCode = 0; Messages = @(); ErrorLines = @() } }
            $global:LASTEXITCODE = 0
            & $referenceReport -Dhis2Hostname 'dhis2.example.org' -Dhis2Scheme '2024' -Dhis2Path '/api: x' `
                -ValidationExceptionFile $exceptions -ReportingPeriodFrom '2024-01-01' `
                -ReportingPeriodTo '2026-10-31' -Quiet -OutputDir (Join-Path $TestDrive 'out') `
                -WarningAction SilentlyContinue 6>$null
            @(& $script:AssertPairsQuoted $global:QuartoArgsLog) | Should -BeNullOrEmpty
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'validationExceptionFile:*' }) |
                Should -BeExactly "validationExceptionFile:'$exceptions'"
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'dhis2Scheme:*' }) |
                Should -BeExactly "dhis2Scheme:'2024'"
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'reportingPeriodFrom:*' }) |
                Should -BeExactly "reportingPeriodFrom:'2024-01-01'"
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'dhis2Path:*' }) |
                Should -BeExactly "dhis2Path:'/api: x'"
        }
    }

    Context 'Build-PartnerReport.ps1' {
        It 'quotes the site code, the scheme that reads as a number, and the path over ": " and " #"' {
            $partnerReport = Join-Path $script:ScriptsDir 'Build-PartnerReport.ps1'
            Mock Get-NeoIPCDepartments { 'DEPT_A1' }
            Mock Test-QuartoInstallation { }
            Mock Invoke-Rscript { [pscustomobject]@{ Status = 'Success'; ExitCode = 0; Messages = @(); ErrorLines = @() } }
            $global:LASTEXITCODE = 0
            & $partnerReport '^DEPT_A1$' -Dhis2Hostname 'dhis2.example.org' -Dhis2Scheme '2024' `
                -Dhis2Path '/api: x #1' -Quiet -OutputDir (Join-Path $TestDrive 'out') `
                -WarningAction SilentlyContinue 6>$null
            @(& $script:AssertPairsQuoted $global:QuartoArgsLog) | Should -BeNullOrEmpty
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'unitCodes:*' }) |
                Should -BeExactly "unitCodes:'DEPT_A1'"
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'dhis2Scheme:*' }) |
                Should -BeExactly "dhis2Scheme:'2024'"
            @($global:QuartoArgsLog | Where-Object { $_ -clike 'dhis2Path:*' }) |
                Should -BeExactly "dhis2Path:'/api: x #1'"
        }
    }
}
