#!/usr/bin/env pwsh
#Requires -Version 7.6

<#
.SYNOPSIS
Write the public page of the validation rules, docs/validation-rules.md.

.DESCRIPTION
Runs the generator at reports/validation-rules-page/validation-rules-page.R,
which assembles the page from the sources the Validation Report reads: the
rule names and the reports' sentence of what the rules do from
reports/common.yaml, each rule's sentence from the report's string resources,
the rule-to-explanation mapping from _mapping.qmd, and the explanations and
correction steps from the report's English section files. Run it after any
change to those sources; the report tests hold the committed page to them
byte for byte and name this command when the page lags behind.

.EXAMPLE
./scripts/Build-ValidationRulesPage.ps1
#>

Set-StrictMode -Version 3.00

$repositoryRoot = Join-Path -Path $PSScriptRoot -ChildPath '..'
Push-Location -LiteralPath $repositoryRoot
try {
    & Rscript 'reports/validation-rules-page/validation-rules-page.R'
    if ($LASTEXITCODE -ne 0) {
        throw "The page generator exited with code $LASTEXITCODE."
    }
} finally {
    Pop-Location
}
