#Requires -Version 7.6

<#
.SYNOPSIS
    Run a script block with environment variables set, restoring the caller's environment afterwards.

.DESCRIPTION
    A script run **in-process** — `.\Build-PartnerReport.ps1` or `& .\Build-PartnerReport.ps1` from a
    PowerShell prompt, or dot-sourcing — shares its environment with the calling session, so every
    `$env:X = ...` it performs persists after it returns. (`pwsh -File Foo.ps1` spawns a child process and
    does not leak, which is why this goes unnoticed in CI and in agent-driven runs while biting developers.)
    Two consequences make it more than untidy:

      * **Credentials persist.** Values such as NEOIPC_DHIS2_TOKEN, NEOIPC_DHIS2_USER, or
        NEOIPC_DHIS2_PASSWORD remain in the session and are inherited by *every* subsequent child process
        — a Quarto render, an R session, anything.
      * **Settings persist.** A leftover LC_ALL, PERLLIB, or PERL_UNICODE changes how a *later* command in
        the same session runs, with no sign that an earlier script left it there.

    This helper snapshots the named variables, applies the new values, runs the block, and restores the
    snapshot in a `finally` — including **removing** variables that did not previously exist, which is
    why it removes with `[Environment]::SetEnvironmentVariable(name, [NullString]::Value, 'Process')`.
    Passing `$null` there does NOT remove the variable: PowerShell coerces it to `''` when binding the
    `[string]` parameter, leaving it empty-but-present, so a consumer's `?? default` never fires.

    Scope of the guarantee (verified, not assumed): `finally` runs on normal completion, on `throw`,
    **and on `exit`** — so a script's early-refusal paths are covered. It cannot run if the host process
    is terminated outright, but that case needs no cover: the environment lives *inside* that process
    and dies with it, so there is no surviving session to leak into. No exit-event handler is warranted;
    a scriptblock attached to `AppDomain.ProcessExit` cannot even run (no runspace at shutdown) and
    raises an unhandled exception instead.

.PARAMETER Variables
    Name/value pairs to apply for the duration of the block. A `$null` value clears that variable for
    the duration, which is useful for ensuring an inherited value cannot influence the block.

.PARAMETER ScriptBlock
    The work to run with those variables in effect.

.EXAMPLE
    Use-ScopedEnvironment -Variables @{ LC_ALL = 'de_DE.UTF-8' } -ScriptBlock {
        Invoke-QuartoRender -FilePath $renderFile
    }
#>
function Use-ScopedEnvironment {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Variables,
        [Parameter(Mandatory)][scriptblock]$ScriptBlock
    )

    # Removing a variable requires [NullString]::Value, NOT $null. PowerShell coerces $null to '' when
    # binding to the [string] parameter of SetEnvironmentVariable, so passing $null leaves an
    # empty-but-PRESENT variable rather than removing it (verified). That difference is not cosmetic: a
    # consumer using `process.env.X ?? default` gets '' instead of the default, because ?? falls back on
    # undefined but not on an empty string.
    $helperRemove = [NullString]::Value
    $helperAsValue = { param($v) if ($null -eq $v) { $helperRemove } else { [string]$v } }

    # Locals carry a $helper prefix: the block runs by dynamic scope inside this function, and a builder
    # script of this repository uses plain names like $saved and $name freely.
    $helperSaved = @{}
    foreach ($helperName in $Variables.Keys) {
        $helperSaved[$helperName] = [Environment]::GetEnvironmentVariable($helperName, 'Process')
    }

    try {
        foreach ($helperKvp in $Variables.GetEnumerator()) {
            [Environment]::SetEnvironmentVariable($helperKvp.Key, (& $helperAsValue $helperKvp.Value), 'Process')
        }
        & $ScriptBlock
    }
    finally {
        # Restore, not clear: a variable the caller already had keeps its original value, and one it did
        # not have is removed entirely. Iterating the snapshot rather than $Variables restores every
        # variable that was applied, whatever the caller's hashtable looks like when the block ends.
        foreach ($helperName in $helperSaved.Keys) {
            [Environment]::SetEnvironmentVariable($helperName, (& $helperAsValue $helperSaved[$helperName]), 'Process')
        }
    }
}
