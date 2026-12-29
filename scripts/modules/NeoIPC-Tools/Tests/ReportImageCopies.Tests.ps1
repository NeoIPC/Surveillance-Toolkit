#Requires -Version 7.6
#requires -Module Pester

<#
.SYNOPSIS
    Holds the reports' PDF builds to leaving no copy of an image beside the PDF.

.DESCRIPTION
    Quarto copies each image that a document takes from its project's folder into the output folder, also for
    a format that holds its images. For the Partner Certificate, that image is the scan of a person's
    signature. A project's `resources` setting keeps the copies away. A small Word document rendered by Quarto
    with the setting of each report shows that it does, since Quarto treats the images of that format alike and
    needs no LaTeX for it. That test skips where Quarto is absent.

.EXAMPLE
    Invoke-Pester -Path scripts/modules/NeoIPC-Tools/Tests/ReportImageCopies.Tests.ps1
#>

BeforeDiscovery {
    # The reports whose sources show an image, and so could leave a copy of it.
    $reports = Join-Path $PSScriptRoot '..' '..' '..' '..' 'reports'
    $script:WithImages = foreach ($folder in Get-ChildItem -LiteralPath $reports -Directory) {
        if (-not (Test-Path -LiteralPath (Join-Path $folder.FullName '_quarto.yml'))) { continue }
        $sources = Get-ChildItem -LiteralPath $folder.FullName -Recurse -File -Include '*.qmd', '*.Rmd'
        if ($sources | Select-String -SimpleMatch '![' -List) { @{ Report = $folder.Name; Folder = $folder.FullName } }
    }
}

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop
}

Describe 'The images of a report''s PDF' {
    It 'is looked at for the reports that show images' -TestCases @{ Found = $WithImages.Report } {
        $Found | Should -Contain 'Partner-Certificate'
        $Found | Should -Contain 'Validation-Report'
    }

    It 'leave no copy in the output folder: <Report>' -ForEach $WithImages {
        if (-not (Get-Command quarto -ErrorAction SilentlyContinue)) {
            Set-ItResult -Skipped -Because 'Quarto is not installed; only a render shows what it copies'
            return
        }

        $project = ConvertFrom-Yaml ([System.IO.File]::ReadAllText((Join-Path $Folder '_quarto.yml')))
        # The setting of the PDF format, or else the project's for every format.
        $resources = @($project.format.pdf.resources ?? $project.resources)
        $left = foreach ($setting in @(), $resources) {
            $scratch = Join-Path $TestDrive "$Report-$($setting.Count)"
            $null = New-Item -ItemType Directory -Path (Join-Path $scratch 'img') -Force
            $yaml = "project:`n  output-dir: out`nresources: $(ConvertTo-Json -InputObject $setting -Depth 100 -Compress)`n"
            [System.IO.File]::WriteAllText((Join-Path $scratch '_quarto.yml'), $yaml)
            [System.IO.File]::WriteAllText((Join-Path $scratch 'a.qmd'), "Text.`n`n![](beside.png)`n`n![](img/below.png)`n")
            foreach ($image in 'beside.png', 'img/below.png') {
                # One white pixel.
                [System.IO.File]::WriteAllBytes((Join-Path $scratch $image), [System.Convert]::FromBase64String(
                        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII='))
            }
            $said = & quarto render (Join-Path $scratch 'a.qmd') --to docx 2>&1 | Out-String
            $LASTEXITCODE | Should -Be 0 -Because $said
            Join-Path $scratch 'out' 'a.docx' | Should -Exist
            , @(Get-ChildItem -LiteralPath (Join-Path $scratch 'out') -Recurse -File -Filter '*.png').Name
        }
        # Without the setting, Quarto leaves both, so that the test would see a copy.
        $left[0] | Sort-Object | Should -Be 'below.png', 'beside.png'
        $left[1] | Should -BeNullOrEmpty
    }
}
