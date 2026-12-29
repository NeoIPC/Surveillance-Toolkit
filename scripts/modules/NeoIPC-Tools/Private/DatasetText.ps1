#Requires -Version 7.6

# What an R expression gives over a serialized dataset, as text. The dataset is read in R, since only R reads its own
# serialization. The expression names it `dataset` and can use the functions of reports/common/reference-editions.R.
function Read-NeoIPCDatasetText {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$DatasetFilePath,

        [Parameter(Mandatory)]
        [string]$EditionTableFilePath,

        [Parameter(Mandatory)]
        [string]$Expression
    )

    foreach ($path in $DatasetFilePath, $EditionTableFilePath) {
        if (-not (Test-Path -LiteralPath $path)) {
            throw "The file '$path' does not exist."
        }
    }
    $reader = "a <- commandArgs(trailingOnly = TRUE); source(a[[1]]); dataset <- jsonlite::unserializeJSON(readLines(a[[2]], warn = FALSE)); cat($Expression)"
    # The exit code is judged below, so a global native-command error preference must not
    # throw over it; the assignment is local to this function's scope.
    $PSNativeCommandUseErrorActionPreference = $false
    $reported = @(& (Get-Command -Name Rscript -ErrorAction Stop).Source --vanilla -e $reader $EditionTableFilePath $DatasetFilePath 2>&1)
    $exitCode = $LASTEXITCODE
    $text = (@($reported | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }) -join '').Trim()
    if ($exitCode -ne 0 -or -not $text) {
        throw "The class or range of the dataset file '$(Split-Path -Leaf $DatasetFilePath)' cannot be read (R reported: $(($reported | ForEach-Object { "$_" }) -join ' '))."
    }
    $text
}
