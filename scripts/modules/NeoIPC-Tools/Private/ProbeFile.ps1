#Requires -Version 7.6

# An empty file with a name of its own, which tells what a folder's rights and its path do not: whether the folder takes
# a file, and where the folder lies.
function Write-NeoIPCProbeFile {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Folder
    )

    $path = [System.IO.Path]::Combine($Folder, ".neoipc-probe-$([guid]::NewGuid().ToString('N'))")
    try {
        [System.IO.File]::WriteAllBytes($path, [byte[]]::new(0))
    } catch {
        throw "The folder '$Folder' takes no file: $($_.Exception.GetBaseException().Message)"
    }
    $path
}

function Clear-NeoIPCProbeFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    # A store that keeps what is written to it is a good place for an archive.
    try { [System.IO.File]::Delete($Path) } catch {
        Write-Warning "The empty file '$Path' stays, since its folder lets nothing be deleted."
    }
}
