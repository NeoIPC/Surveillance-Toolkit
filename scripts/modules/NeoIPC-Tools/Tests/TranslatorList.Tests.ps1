#Requires -Version 7.6

<#
.SYNOPSIS
    Tests the list of those who improved a translation, and how the localization hands it to the reports.

.DESCRIPTION
    Export-NeoIPCTranslatorList checks translators.yaml and writes its part on the reports to
    reports/common/translators.<language>.yaml. The first tests run it over invented lists, since a name is a person's;
    the others over the committed one and the steps of Invoke-Localization.ps1 that call it.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/TranslatorList.Tests.ps1
#>

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../../..')).Path
    Import-Module (Join-Path $PSScriptRoot '..' 'NeoIPC-Tools.psd1') -Force
    Import-Module powershell-yaml

    # The files written from a list with this text, by their names.
    function script:Get-Written {
        param([string]$Text, [switch]$Preview)
        $folder = (New-Item -ItemType Directory -Path (Join-Path $TestDrive (New-Guid))).FullName
        $list = Join-Path $folder 'translators.yaml'
        [System.IO.File]::WriteAllText($list, ($Text -replace "`r`n", "`n"))
        $out = (New-Item -ItemType Directory -Path (Join-Path $folder 'out')).FullName
        $records = @(Export-NeoIPCTranslatorList -Path $list -ReportDirectory $out -WhatIf:$Preview)
        [pscustomobject]@{ Records = $records; Files = @(Get-ChildItem -LiteralPath $out -File) }
    }
}

Describe 'Export-NeoIPCTranslatorList' {
    Context 'over invented lists' {
        It 'writes a file for each language, with the names as they stand and in their order' {
            $written = Get-Written @'
reports:
  de:
    improved_by_people: true
    contributors: ["Zoë \"Zo\" Müller", "a_pseudonym*", Анна Приклад]
  sv:
    improved_by_people: true
    contributors: []
  fr:
    improved_by_people: false
'@
            $written.Files.Name | Sort-Object | Should -BeExactly @('translators.de.yaml', 'translators.fr.yaml', 'translators.sv.yaml')
            $read = @{}
            foreach ($file in $written.Files) { $read[$file.Name] = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Yaml -Ordered }
            $read['translators.de.yaml']['improved_by_people'] | Should -BeTrue
            @($read['translators.de.yaml']['contributors']) | Should -BeExactly @('Zoë "Zo" Müller', 'a_pseudonym*', 'Анна Приклад')
            $read['translators.sv.yaml']['improved_by_people'] | Should -BeTrue
            @($read['translators.sv.yaml']['contributors']).Count | Should -Be 0
            $read['translators.fr.yaml']['improved_by_people'] | Should -BeExactly $false
            @($read['translators.fr.yaml']['contributors']).Count | Should -Be 0

            $written.Records.Language | Should -BeExactly @('de', 'sv', 'fr')
            $written.Records.ImprovedByPeople | Should -Be @($true, $true, $false)
            $written.Records.Names | Should -Be @(3, 0, 0)
            # Every file is in the portable subset of YAML, with LF and without a byte order mark.
            foreach ($file in $written.Files) {
                $bytes = [System.IO.File]::ReadAllBytes($file.FullName)
                $bytes | Should -Not -Contain 13
                $bytes[0] | Should -Be 0x23
                & (Get-Module NeoIPC-Tools) { param($Text) Get-NeoIPCYamlPortabilityFinding -Text $Text } (Get-Content -Raw -LiteralPath $file.FullName) |
                    Should -BeNullOrEmpty
            }
        }

        It 'writes nothing with -WhatIf' {
            $written = Get-Written -Preview "reports:`n  de:`n    improved_by_people: false`n"
            $written.Records.Language | Should -BeExactly 'de'
            $written.Files | Should -BeNullOrEmpty
        }

        It 'deletes the file of a language that has left the list, and no other file' {
            $folder = (New-Item -ItemType Directory -Path (Join-Path $TestDrive (New-Guid))).FullName
            $out = (New-Item -ItemType Directory -Path (Join-Path $folder 'out')).FullName
            $list = Join-Path $folder 'translators.yaml'
            $de = "reports:`n  de:`n    improved_by_people: false`n"
            [System.IO.File]::WriteAllText($list, "$de  sv:`n    improved_by_people: true`n    contributors: [A Name]`n")
            # Files that the export did not write, two of them by names that could be a language's.
            $others = 'translators.yaml', 'translators.sv.yaml.txt', 'list-names.sv.yaml', 'translators.notes.yaml', 'translators.a.b.yaml'
            foreach ($name in $others) { [System.IO.File]::WriteAllText((Join-Path $out $name), "kept`n") }
            $null = Export-NeoIPCTranslatorList -Path $list -ReportDirectory $out
            Test-Path -LiteralPath (Join-Path $out 'translators.sv.yaml') | Should -BeTrue

            [System.IO.File]::WriteAllText($list, $de)
            $null = Export-NeoIPCTranslatorList -Path $list -ReportDirectory $out -WhatIf
            Test-Path -LiteralPath (Join-Path $out 'translators.sv.yaml') | Should -BeTrue -Because 'a preview changes nothing'
            # A list with a mistake leaves everything as it stands.
            [System.IO.File]::WriteAllText($list, "$de    contributors: []`n")
            { Export-NeoIPCTranslatorList -Path $list -ReportDirectory $out } | Should -Throw
            Test-Path -LiteralPath (Join-Path $out 'translators.sv.yaml') | Should -BeTrue
            [System.IO.File]::WriteAllText($list, $de)
            $null = Export-NeoIPCTranslatorList -Path $list -ReportDirectory $out
            (Get-ChildItem -LiteralPath $out).Name | Sort-Object | Should -BeExactly (@($others + 'translators.de.yaml') | Sort-Object)
        }

        # Only a run that ends tells anyone that the documents still name a person who has withdrawn. The 'Stop' of a script
        # that is called from a session does not reach a module's functions, so the export is called from one here.
        It 'ends the calling script where it cannot <Case>' -ForEach @(
            @{ Case = 'delete the file of a language that has left the list'; Held = 'translators.sv.yaml'; Share = 'Read' }
            @{ Case = 'read the file of a language that has left the list'; Held = 'translators.sv.yaml'; Share = 'None' }
            @{ Case = 'write the file of a language'; Held = 'translators.de.yaml'; Share = 'Read' }
        ) {
            if (-not $IsWindows -and (id -u) -eq '0') { Set-ItResult -Skipped -Because 'nothing holds a file from root'; return }
            $folder = (New-Item -ItemType Directory -Path (Join-Path $TestDrive (New-Guid))).FullName
            $out = (New-Item -ItemType Directory -Path (Join-Path $folder 'out')).FullName
            $list = Join-Path $folder 'translators.yaml'
            $people = "    improved_by_people: true`n    contributors:"
            [System.IO.File]::WriteAllText($list, "reports:`n  de:`n$people [A Name]`n  sv:`n$people [A Name]`n")
            $null = Export-NeoIPCTranslatorList -Path $list -ReportDirectory $out
            [System.IO.File]::WriteAllText($list, "reports:`n  de:`n$people []`n")
            $script = Join-Path $folder 'call.ps1'
            [System.IO.File]::WriteAllText($script, (@(
                        'param($Module, $List, $Out)'
                        '$ErrorActionPreference = ''Stop'''
                        'Import-Module $Module'
                        '$null = Export-NeoIPCTranslatorList -Path $List -ReportDirectory $Out'
                        '''WENT ON'''
                    ) -join "`n"))

            # Windows keeps a file that is open from others, and elsewhere the rights to the file and its folder do.
            $path = Join-Path $out $Held
            $open = $null
            if ($IsWindows) { $open = [System.IO.File]::Open($path, 'Open', 'Read', $Share) }
            else {
                chmod ($Share -eq 'None' ? '000' : '444') $path
                chmod 555 $out
            }
            try {
                # Not by -File, which runs a script in the global scope, where its 'Stop' holds for the module as well.
                $said = & pwsh -NoProfile -NonInteractive -Command "& '$script' '$(Join-Path $PSScriptRoot '..' 'NeoIPC-Tools.psd1')' '$list' '$out'" 2>&1 | Out-String
                $LASTEXITCODE | Should -Not -Be 0 -Because $said
                $said | Should -Not -Match 'WENT ON'
            } finally {
                if ($open) { $open.Dispose() } else { chmod 755 $out; chmod 644 $path }
            }
        }

        It 'deletes the file of a language that has left the list where it is read-only' {
            $folder = (New-Item -ItemType Directory -Path (Join-Path $TestDrive (New-Guid))).FullName
            $list = Join-Path $folder 'translators.yaml'
            $out = (New-Item -ItemType Directory -Path (Join-Path $folder 'out')).FullName
            [System.IO.File]::WriteAllText($list, "reports:`n  de:`n    improved_by_people: false`n  sv:`n    improved_by_people: false`n")
            $null = Export-NeoIPCTranslatorList -Path $list -ReportDirectory $out
            (Get-Item -LiteralPath (Join-Path $out 'translators.sv.yaml')).IsReadOnly = $true
            [System.IO.File]::WriteAllText($list, "reports:`n  de:`n    improved_by_people: false`n")
            $null = Export-NeoIPCTranslatorList -Path $list -ReportDirectory $out
            (Get-ChildItem -LiteralPath $out).Name | Should -BeExactly 'translators.de.yaml'
        }

        It 'writes a name in one form, without the white space around it' {
            # An o and a combining diaeresis become one letter, and a run of spaces one space.
            $written = Get-Written "reports:`n  de:`n    improved_by_people: true`n    contributors: [`"  Zo`u{0308}e  B`u{00A0} C `"]`n"
            $read = Get-Content -Raw -LiteralPath $written.Files[0].FullName | ConvertFrom-Yaml -Ordered
            @($read['contributors']) | Should -BeExactly "Z`u{00F6}e B C"
        }

        It 'takes <_>' -ForEach @(
            "Bo `"Bob`" O'Neil-Lee", 'Sam Doe Jr.', 'J. R. Smith', 'a_pseudonym*', 'user42', 'born1987', 'St.John', "Łukasz Żółć",
            "Nguyễn Thị Ánh", "Γιώργος Παπαδόπουλος", "Олексій Ґудзь", "Mary–Ann D’Arc", '{names} $1 #2 \x',
            'M.ª José Pérez', 'Əli Məmmədov', 'Ŋa Ɛwe Ɔbɛ', "Anne`u{2011}Marie D´Arc", 'Dr. med. Anna Muster', 'A.van Dijk', 'Anna M.Ch.'
        ) {
            $quoted = $_.Replace('\', '\\').Replace('"', '\"')
            $written = Get-Written "reports:`n  de:`n    improved_by_people: true`n    contributors: [`"$quoted`"]`n"
            $read = Get-Content -Raw -LiteralPath $written.Files[0].FullName | ConvertFrom-Yaml -Ordered
            @($read['contributors']) | Should -BeExactly $_
        }

        It 'takes 10 names and refuses 11, for which a place has to be found' {
            $ten, $eleven = foreach ($count in 10, 11) {
                $names = (1..$count | ForEach-Object { "Name $_" }) -join ', '
                "reports:`n  de:`n    improved_by_people: true`n    contributors: [$names]`n"
            }
            (Get-Written $ten).Records.Names | Should -Be 10
            { Get-Written $eleven } | Should -Throw '*11 names*10*'
        }

        It 'refuses <Case>, and writes no file' -ForEach @(
            @{ Case = 'a name under false'; Entry = '{ improved_by_people: false, contributors: [A Name] }'; Says = '*de*improved_by_people*false*' }
            @{ Case = 'an empty list under false'; Entry = '{ improved_by_people: false, contributors: [] }'; Says = '*de*improved_by_people*false*' }
            @{ Case = 'a language that does not say whether people improved it'; Entry = '{ contributors: [A Name] }'; Says = '*de*improved_by_people*' }
            @{ Case = 'people without a list of names'; Entry = '{ improved_by_people: true }'; Says = '*de*contributors*' }
            @{ Case = 'people said by a text'; Entry = '{ improved_by_people: "true", contributors: [] }'; Says = '*de*improved_by_people*' }
            @{ Case = 'a single name that is no list'; Entry = '{ improved_by_people: true, contributors: A Name }'; Says = '*de*contributors*' }
            @{ Case = 'another detail of a person'; Entry = '{ improved_by_people: true, contributors: [{ name: A Name, agreed: "2027-01-01" }] }'; Says = '*de*contributors*' }
            @{ Case = 'an unknown key'; Entry = '{ improved_by_people: true, contributors: [], a.name@example.org: "x" }'; Says = '*de*a key beside*' }
        ) {
            $folder = (New-Item -ItemType Directory -Path (Join-Path $TestDrive (New-Guid))).FullName
            $list = Join-Path $folder 'translators.yaml'
            # The sound language stands first, so that nothing is written before the whole list is checked.
            [System.IO.File]::WriteAllText($list, "reports:`n  fr:`n    improved_by_people: false`n  de: $Entry`n")
            $refusal = { Export-NeoIPCTranslatorList -Path $list -ReportDirectory $folder } | Should -Throw $Says -PassThru
            $refusal.Exception.Message | Should -Not -Match 'A Name|example'
            (Get-ChildItem -LiteralPath $folder).Name | Should -BeExactly 'translators.yaml'
        }

        # A build log is public, so the message names the place of a name in the list and not the name.
        It 'refuses <Case> by its place in the list' -ForEach @(
            @{ Case = 'an address beside a name'; Name = 'A Name <a.name@example.org>'; Says = 'an address' }
            @{ Case = 'a part of an address, its opening mark'; Name = 'A Name <x'; Says = 'an address' }
            @{ Case = 'a part of an address, its closing mark'; Name = 'A Name x>'; Says = 'an address' }
            @{ Case = 'an address in place of a name'; Name = 'a.name@example.org'; Says = 'an address' }
            @{ Case = 'an address with another at-sign'; Name = "a.name`u{FF20}example"; Says = 'an address' }
            @{ Case = 'an address with its at-sign in words'; Name = 'anna (at) example'; Says = 'an address' }
            @{ Case = 'a web address'; Name = 'https://example.org/a'; Says = 'an address' }
            @{ Case = 'an address with a small at-sign'; Name = "a.name`u{FE6B}example"; Says = 'an address' }
            @{ Case = 'an address with its at-sign in German and braces'; Name = 'anna {ät} example'; Says = 'an address' }
            @{ Case = 'a part of an address, its slash'; Name = 'Anna/example'; Says = 'an address' }
            @{ Case = 'a web address by its host'; Name = 'WWW.example'; Says = 'an address' }
            @{ Case = 'a web address by nothing but its host'; Name = 'www.x1'; Says = 'an address' }
            @{ Case = 'a web address by its domain'; Name = 'Anna, example.org'; Says = 'a full stop between two words' }
            @{ Case = 'a web address in capitals'; Name = 'Anna EXAMPLE.ORG'; Says = 'a full stop between two words' }
            @{ Case = 'a web address with a digit before its ending'; Name = 'anna, web24.de'; Says = 'a full stop between two words' }
            @{ Case = 'a web address with one letter before its ending'; Name = 'Anna, x.com'; Says = 'a full stop between two words' }
            # The message says what to do, since this one is no address.
            @{ Case = 'a title without its space'; Name = 'Dr.med. Anna Muster'; Says = 'Put a space behind an abbreviation' }
            @{ Case = 'a link for mail'; Name = 'mailto:anna'; Says = 'an address' }
            @{ Case = 'a telephone number'; Name = 'Anna 030 12345'; Says = 'more than 4 digits' }
            @{ Case = 'an identifier of a person'; Name = '0000-0002-1825-0097'; Says = 'more than 4 digits' }
            @{ Case = 'an empty name'; Name = ' '; Says = 'empty' }
            @{ Case = 'a name without a letter'; Name = '*-*'; Says = 'no letter' }
            @{ Case = 'a name on two lines'; Name = 'A\nName'; Says = 'cannot be seen' }
            @{ Case = 'a name that cannot be seen'; Name = "`u{200B}"; Says = 'cannot be seen' }
            @{ Case = 'a mark that turns the direction'; Name = "Anna`u{202E}"; Says = 'cannot be seen' }
            @{ Case = 'a name in Hebrew letters'; Name = "`u{05E2}`u{05E0}`u{05EA}"; Says = 'not among those that the reports print' }
            @{ Case = 'a name in Arabic letters'; Name = "`u{0622}`u{0646}`u{0627}"; Says = 'not among those that the reports print' }
            @{ Case = 'a name in Chinese letters'; Name = "`u{5B89}`u{5A1C}"; Says = 'not among those that the reports print' }
            @{ Case = 'a name twice'; Name = 'First'; Says = 'the same as name 1' }
            @{ Case = 'a name twice with other white space'; Name = " First`u{00A0}"; Says = 'the same as name 1' }
            @{ Case = 'a name twice in another form of its letters'; First = "Zo`u{00EB}"; Name = "Zoe`u{0308}"; Says = 'the same as name 1' }
        ) {
            $ahead = $First ? $First : 'First'
            $refusal = { Get-Written "reports:`n  de:`n    improved_by_people: true`n    contributors: [`"$ahead`", `"$Name`"]`n" } | Should -Throw -PassThru
            $refusal.Exception.Message | Should -Match ([regex]::Escape($Says))
            $refusal.Exception.Message | Should -Match "'de'.*\bname 2\b"
            $refusal.Exception.Message | Should -Not -Match 'anna|example|a\.name|First|12345|0097'
        }

        It 'refuses <Case>' -ForEach @(
            @{ Case = 'a product whose documents print no names'; Text = "reports: {}`na.name@example.org: {}`n"; Says = '*product 2*print no names*reports*' }
            @{ Case = 'a list without the reports'; Text = "{}`n"; Says = '*reports*' }
            @{ Case = 'a language in capitals'; Text = "reports:`n  de:`n    improved_by_people: false`n  FR:`n    improved_by_people: false`n"; Says = '*language 2*' }
            @{ Case = 'an address in place of a language'; Text = "reports:`n  a.name@example.org:`n    improved_by_people: false`n"; Says = '*language 1*' }
            @{ Case = 'a language with a territory, which no report looks for'; Text = "reports:`n  pt_BR:`n    improved_by_people: false`n"; Says = '*language 1*' }
            @{ Case = 'English, from which the others are translated'; Text = "reports:`n  en:`n    improved_by_people: false`n"; Says = '*language 1*' }
            @{ Case = 'a value that readers of YAML take for different things'; Text = "reports:`n  de:`n    improved_by_people: true`n    contributors: [0x4711815]`n"; Says = '*line 4*quotation marks*' }
            @{ Case = 'a text that is no YAML'; Text = "reports:`n  de: [a.name@example.org`n"; Says = '*line*' }
        ) {
            $refusal = { Get-Written $Text } | Should -Throw $Says -PassThru
            $refusal.Exception.Message | Should -Not -Match 'example|4711'
        }

        It 'takes no sign that the text font of the reports lacks' {
            if (-not (Get-Command lualatex -ErrorAction SilentlyContinue)) { Set-ItResult -Skipped -Because 'LuaLaTeX is not installed'; return }
            $signs = & (Get-Module NeoIPC-Tools) { $script:NeoIPCTranslatorNameSigns }
            $letters = -join (0x21..0xFFFF).Where({ ($_ -lt 0xD800 -or $_ -gt 0xDFFF) -and [string][char]$_ -cmatch "^[$signs]$" -and [string][char]$_ -cmatch '[\p{L}\p{M}\p{P}\p{S}]' }).ForEach({ "\char$_ " })
            $source = @(
                '\documentclass{article}\usepackage{fontspec}'
                '\IfFontExistsTF{EB Garamond}{}{\typeout{NO FONT}\stop}'
                '\setmainfont{EB Garamond}\tracinglostchars=2'
                "\begin{document}$letters\end{document}"
            ) -join "`n"
            [System.IO.File]::WriteAllText((Join-Path $TestDrive 'signs.tex'), $source)
            Push-Location $TestDrive
            try { $null = & lualatex -interaction=nonstopmode signs.tex 2>&1 } finally { Pop-Location }
            $log = [System.IO.File]::ReadAllText((Join-Path $TestDrive 'signs.log'))
            if ($log -match 'NO FONT') { Set-ItResult -Skipped -Because 'EB Garamond is not installed'; return }
            $log | Should -Match 'Output written on signs.pdf'
            @([regex]::Matches($log, 'Missing character: There is no (\S+)').ForEach({ $_.Groups[1].Value })) | Should -BeNullOrEmpty
        }
    }

    Context 'over the committed list' {
        It 'has an entry for each language in which a report comes, and for no other' {
            $out = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'committed')).FullName
            $written = @(Export-NeoIPCTranslatorList -ReportDirectory $out)
            $languages = Get-ChildItem -Path (Join-Path $script:repoRoot 'reports') -Directory |
                ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Filter "$($_.Name).*.qmd" } |
                ForEach-Object { $_.BaseName.Split('.')[1] } | Sort-Object -Unique
            $languages | Should -Contain 'de'
            $written.Language | Sort-Object | Should -BeExactly $languages
        }
    }

    Context 'in the localization pipeline' {
        It 'takes its step with <Arguments>' -ForEach @(
            @{ Arguments = '-Update -NonInteractive' }
            @{ Arguments = '-Update -Config reports -NonInteractive' }
            @{ Arguments = '-Render -Config reports' }
        ) {
            $said = & pwsh -NoProfile -NonInteractive -Command "& '$(Join-Path $script:repoRoot 'scripts' 'Invoke-Localization.ps1')' $Arguments -DryRun" *>&1
            $said | Out-String | Should -Match 'Export-NeoIPCTranslatorList'
        }

        It 'has git ignore the files, which are build output, and keep the list' {
            git -C $script:repoRoot check-ignore --quiet -- 'reports/common/translators.de.yaml'
            $LASTEXITCODE | Should -Be 0
            git -C $script:repoRoot check-ignore --quiet -- 'translators.yaml'
            $LASTEXITCODE | Should -Be 1
        }
    }
}
