#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Pester tests for the folder a report build writes to, as a caller names it.

.DESCRIPTION
    Tests Resolve-NeoIPCReportFolder and Initialize-NeoIPCReportFolder, and runs each of the five report
    builders in a child pwsh with a home folder of the test's own, to see which folder a tilde in
    -OutputDir makes. Every builder makes that folder before its first child, so a stub quarto and files
    that are no datasets do, and a build that fails after it is no finding. No DHIS2 instance is reached:
    the host is a reserved name that never resolves, the token is synthetic, and that of the environment
    is taken from the child.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportFolder.Tests.ps1
#>

BeforeAll {
    $script:ScriptsDir = (Resolve-Path (Join-Path $PSScriptRoot '..' '..' '..')).Path
    Import-Module (Join-Path $PSScriptRoot '..' 'NeoIPC-Tools.psd1') -Force
}

Describe 'Resolve-NeoIPCReportFolder' {
    BeforeAll {
        $script:Caller = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'caller')).FullName
        $script:FileSystem = Get-PSProvider -PSProvider FileSystem
        $script:SavedHome = $FileSystem.Home
        $FileSystem.Home = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'home')).FullName
        Push-Location -LiteralPath $Caller
    }

    AfterAll {
        Pop-Location
        $FileSystem.Home = $SavedHome
    }

    It 'takes <Typed> for the folder <Folder>, which need not exist' -ForEach @(
        @{ Typed = 'reports'; Folder = 'caller/reports' }
        @{ Typed = '../beside/./reports'; Folder = 'beside/reports' }
        @{ Typed = '~'; Folder = 'home' }
        @{ Typed = '~/reports'; Folder = 'home/reports' }
        @{ Typed = './~/reports'; Folder = 'caller/~/reports' }
    ) {
        Resolve-NeoIPCReportFolder -Path $Typed | Should -Be ([System.IO.Path]::GetFullPath((Join-Path $TestDrive $Folder)))
        Test-Path -LiteralPath (Join-Path $TestDrive 'caller/reports') | Should -BeFalse -Because 'a preview asks, too'
    }

    It 'takes a path on a drive that the caller made for themselves' {
        # In the caller's own scope, which a module's functions do not see.
        New-PSDrive -Name OwnReports -PSProvider FileSystem -Root $Caller | Out-Null
        Resolve-NeoIPCReportFolder -Path 'OwnReports:/out' | Should -Be (Join-Path $Caller 'out')
    }

    It 'refuses <Typed>, which is no folder' -ForEach @(
        @{ Typed = 'Env:/reports'; Message = "*folder 'Env:/reports'*not in the file system*" }
        @{ Typed = 'NoSuchDrive:/reports'; Message = "*folder 'NoSuchDrive:/reports' cannot be resolved*" }
    ) {
        { Resolve-NeoIPCReportFolder -Path $Typed } | Should -Throw $Message
    }

    It 'refuses a relative path from a location that is no folder' {
        Push-Location -LiteralPath Env:
        try { { Resolve-NeoIPCReportFolder -Path 'reports' } | Should -Throw '*not in the file system*' } finally { Pop-Location }
    }
}

Describe 'Initialize-NeoIPCReportFolder' {
    BeforeAll {
        $script:Taken = Join-Path $TestDrive 'taken'
        'a file' | Set-Content -LiteralPath $Taken -Encoding utf8NoBOM
    }

    It 'makes a folder with those above it, and takes one that is there' {
        $folder = Join-Path $TestDrive 'made/below'
        foreach ($time in 1, 2) {
            Initialize-NeoIPCReportFolder -Path $folder -Parameter '-OutputDir' | Should -BeNullOrEmpty
            Test-Path -LiteralPath $folder -PathType Container | Should -BeTrue
        }
    }

    It 'makes nothing in a preview' {
        $folder = Join-Path $TestDrive 'previewed'
        Initialize-NeoIPCReportFolder -Path $folder -Parameter '-OutputDir' -WhatIf
        Test-Path -LiteralPath $folder | Should -BeFalse
    }

    It 'refuses the path of a file, also for a caller who silences errors' {
        { Initialize-NeoIPCReportFolder -Path $Taken -Parameter '-BackupDir' -ErrorAction SilentlyContinue } |
            Should -Throw "The path of -BackupDir, '*taken', is a file. Name a folder."
    }

    It 'refuses a path below a file' {
        { Initialize-NeoIPCReportFolder -Path (Join-Path $Taken 'below') -Parameter '-BackupDir' } | Should -Throw '*taken*'
    }
}

Describe 'A path that the caller of a report build names' {
    BeforeAll {
        $script:StubsDir = (New-Item -ItemType Directory -Path (Join-Path $TestDrive 'stubs')).FullName
        @'
#!/usr/bin/env pwsh
#Requires -Version 7.6
if ($args.Length -gt 0 -and $args[0] -eq 'check') { Write-Output 'Quarto installation check ok.' }
if ($args -contains 'render') { $args | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'render.txt') -Encoding utf8NoBOM }
if ($env:NEOIPC_FAKE_QUARTO_FAILS -and $args -contains 'render') {
    'ERROR: the stand-in cannot render.', 'It lacks a page.'
    exit 1
}
exit 0
'@ | Set-Content -LiteralPath (Join-Path $StubsDir 'quarto.ps1') -Encoding utf8NoBOM
        'no dataset' | Set-Content -LiteralPath (Join-Path $TestDrive 'file.txt') -Encoding utf8NoBOM

        # A build in a child, called from a folder that the test looks into afterwards.
        $script:Quote = { param($Text) "'" + ($Text -replace "'", "''") + "'" }
        $script:BuildFrom = {
            param([string]$Builder, [string]$Arguments, [string]$OutputDir, [string]$Session, [string]$Fails)
            $root = (New-Item -ItemType Directory -Path (Join-Path $TestDrive ([guid]::NewGuid().ToString('N')))).FullName
            $build = [pscustomobject]@{ Home = Join-Path $root 'home'; Caller = Join-Path $root 'caller'; Exit = $null; Text = $null }
            New-Item -ItemType Directory -Path $build.Home, $build.Caller | Out-Null
            $runner = Join-Path $root 'runner.ps1'
            $lines = @(
                '$PSStyle.OutputRendering = ''PlainText'''
                # The other view breaks a message at the child's width and puts a mark into it.
                '$ErrorView = ''NormalView'''
                "(Get-PSProvider -PSProvider FileSystem).Home = $(& $Quote $build.Home)"
                "`$env:PATH = $(& $Quote $StubsDir) + [System.IO.Path]::PathSeparator + `$env:PATH"
                "`$env:NEOIPC_DHIS2_HOST = 'invalid.invalid'"
                "`$env:NEOIPC_FAKE_QUARTO_FAILS = '$Fails'"
                '[Environment]::SetEnvironmentVariable(''NEOIPC_DHIS2_TOKEN'', [NullString]::Value, ''Process'')'
                "New-PSDrive -Name Own -PSProvider FileSystem -Root $(& $Quote $TestDrive) | Out-Null"
                "Set-Location -LiteralPath $(& $Quote $build.Caller)"
                "& $(& $Quote (Join-Path $ScriptsDir $Builder)) $($Arguments -creplace 'FILE', (& $Quote (Join-Path $TestDrive 'file.txt'))) -OutputDir $(& $Quote $OutputDir)"
                '''The caller goes on.'''
                'exit $LASTEXITCODE'
            )
            if ($Session) { $lines = @("`$global:ErrorActionPreference = '$Session'") + $lines }
            [System.IO.File]::WriteAllText($runner, ($lines -join "`n"), [System.Text.UTF8Encoding]::new($false))
            $output = @(& (Get-Command pwsh).Source -NoProfile -NonInteractive -File $runner 2>&1)
            $build.Exit = $LASTEXITCODE
            $build.Text = ($output -join ' ') -replace '\s+', ' '
            $build
        }
    }

    Context 'The output folder of <Builder>' -ForEach @(
        # The first two end at the file that is no dataset, and the others at the stub's render.
        @{ Builder = 'Build-PartnerReport.ps1'; Arguments = '-DataFile FILE'; Fails = 'Could not extract unit codes' }
        @{ Builder = 'Build-ReferenceReport.ps1'; Arguments = '-DataFile FILE'; Fails = 'file\.txt' }
        @{ Builder = 'Build-ValidationReport.ps1'; Arguments = "-Combined -Token 'd2p_$('a' * 44)ABC123'"; Fails = 'cannot render\..*It lacks a page\..*Quarto render failed for combined' }
        @{ Builder = 'Build-PatientDataReport.ps1'; Arguments = "-PatientId P1 -DepartmentCode AT_TEST_TEST -Token 'd2p_$('a' * 44)ABC123'"; Fails = 'cannot render\..*It lacks a page\..*Quarto render failed for P1' }
        @{ Builder = 'Build-PartnerCertificate.ps1'; Arguments = "-Signatory S -SignatureImagePath FILE -StartYear 2024 -EndYear 2025 -NumberOfPatients 1 -HospitalName H -Token 'd2p_$('a' * 44)ABC123'"; Fails = 'cannot render\..*It lacks a page\..*Quarto render failed for H' }
    ) {
        It 'lies in the home folder for a tilde, and nothing in the caller''s location' {
            $build = & $BuildFrom $Builder $Arguments '~/reports'
            Test-Path -LiteralPath (Join-Path $build.Home 'reports') -PathType Container | Should -BeTrue -Because $build.Text
            @(Get-ChildItem -LiteralPath $build.Caller -Force) | Should -BeNullOrEmpty
        }

        It 'is refused where the path leads to no folder, which stops the calling script, too' {
            foreach ($silence in '', ' -ErrorAction SilentlyContinue') {
                $build = & $BuildFrom $Builder "$Arguments$silence" 'Env:/reports'
                $build.Exit | Should -Not -Be 0
                $build.Text | Should -Match 'not in the file system'
                $build.Text | Should -Not -Match 'The caller goes on|Build status'
                @(Get-ChildItem -LiteralPath $build.Home, $build.Caller -Force) | Should -BeNullOrEmpty
            }
        }

        It 'is refused where its path is a file, which stops the calling script, whatever its session does with errors: <_>' -ForEach 'Continue', 'Stop' {
            # Without a token, a build that asked for the user's name first would end there.
            $build = & $BuildFrom $Builder ($Arguments -replace " -Token '\w+'") (Join-Path $TestDrive 'file.txt') $_
            $build.Exit | Should -Not -Be 0
            $build.Text | Should -Match "The path of -OutputDir, '.*file\.txt', is a file\."
            $build.Text | Should -Not -Match 'The caller goes on|Build status'
        }

        It 'is refused in a session that silences errors, whose script goes on without a report' {
            $build = & $BuildFrom $Builder $Arguments 'Env:/reports' 'SilentlyContinue'
            $build.Text | Should -Match 'The caller goes on'
            $build.Text | Should -Not -Match 'Build status'
            @(Get-ChildItem -LiteralPath $build.Home, $build.Caller -Force) | Should -BeNullOrEmpty
        }

        It 'gets the whole word on a build that fails, whatever its session does with errors: <_>' -ForEach 'Continue', 'Stop', 'SilentlyContinue' {
            $build = & $BuildFrom $Builder "$Arguments -JsonReport" '~/reports' $_ 'fails'
            $build.Text | Should -Match $Fails
            # A failed build writes its status as an error, and the child's two streams arrive in no fixed order.
            $build.Text | Should -Match 'Build status: failed'
            $build.Text | Should -Match 'Outputs:.*Build report: .*The caller goes on'
            $build.Exit | Should -Be 1
            @(Get-ChildItem -LiteralPath (Join-Path $build.Home 'reports') -Filter '*-Build.json') | Should -HaveCount 1
        }
    }

    It 'is refused for a signature image at <Image>, before a folder is made or the user asked, which stops the calling script: <Session>' -ForEach @(
        @{ Image = 'missing.png'; Refusal = 'Signature image not found: missing\.png'; Session = 'Continue' }
        @{ Image = 'missing.png'; Refusal = 'Signature image not found: missing\.png'; Session = 'Stop' }
        @{ Image = '../home'; Refusal = "The path of the signature image, '\.\./home', is no file\."; Session = 'Continue' }
    ) {
        $build = & $BuildFrom 'Build-PartnerCertificate.ps1' "-Signatory S -SignatureImagePath $Image -StartYear 2024 -EndYear 2025 -NumberOfPatients 1 -HospitalName H" '~/reports' $Session
        $build.Exit | Should -Not -Be 0
        $build.Text | Should -Match $Refusal
        $build.Text | Should -Not -Match 'The caller goes on|Build status'
        @(Get-ChildItem -LiteralPath $build.Home, $build.Caller -Force) | Should -BeNullOrEmpty
    }

    # Quarto runs in the report's folder and knows neither the caller's location nor their drives.
    It 'leads the render of <Builder> to the file at <Path>' -ForEach @(
        foreach ($path in '../../file.txt', 'Own:/file.txt') {
            @{ Path = $path; Builder = 'Build-PartnerCertificate.ps1'; Report = 'Partner-Certificate'; Parameter = 'signatureImagePath'
                Arguments = "-SignatureImagePath $path -Signatory S -StartYear 2024 -EndYear 2025 -NumberOfPatients 1 -HospitalName H" }
            @{ Path = $path; Builder = 'Build-ValidationReport.ps1'; Report = 'Validation-Report'; Parameter = 'validationExceptionFile'
                Arguments = "-ValidationExceptionFile $path -Combined" }
        }
    ) {
        $build = & $BuildFrom $Builder "$Arguments -Token 'd2p_$('a' * 44)ABC123'" '~/reports'
        $given = @(Get-Content -LiteralPath (Join-Path $StubsDir 'render.txt')) -like "${Parameter}:*"
        $given | Should -HaveCount 1 -Because $build.Text
        $value = $given[0].Substring($Parameter.Length + 1).Trim("'")
        [System.IO.Path]::GetFullPath($value, (Join-Path $ScriptsDir '..' 'reports' $Report)) |
            Should -Be ([System.IO.Path]::GetFullPath((Join-Path $TestDrive 'file.txt')))
    }

    It 'leads R to a stored dataset on such a drive, which it reads and finds to be none' {
        $build = & $BuildFrom 'Build-ReferenceReport.ps1' '-DataFile Own:/file.txt' '~/reports'
        $build.Text | Should -Match 'not a serialized reference dataset \(R reported: .*no dataset'
    }
}
