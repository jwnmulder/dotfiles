Set-StrictMode -Version 3.0
$ErrorActionPreference = "Stop"

$userprofile = "$env:USERPROFILE"
$userprofile_documents = "$env:USERPROFILE\Documents"  # local folder, never OneDrive
$mydocuments = [environment]::getfolderpath("mydocuments")  # can be a local or OneDrive folder

# Prints all profile locations
# $profile | Select-Object *

# Sync profile for PowerShell Desktop (built-in)
New-Item -Path "$mydocuments\WindowsPowerShell" -ItemType Directory -Force | Out-Null
Copy-Item "$userprofile\.config\powershell\powershell-profile-template.ps1" -Destination "$mydocuments\WindowsPowerShell\Microsoft.PowerShell_profile.ps1"

# Sync profile for PowerShell Core (separately installed PowerShell, version 7+)
New-Item -Path "$mydocuments\PowerShell" -ItemType Directory -Force | Out-Null
Copy-Item "$userprofile\.config\powershell\powershell-profile-template.ps1" -Destination "$mydocuments\PowerShell\Microsoft.PowerShell_profile.ps1"

# Check for old folders if the known folder 'Document' is on OneDrive aka Known Folder Move (KFM)
if (-not [string]::Equals(
    [System.IO.Path]::GetFullPath($mydocuments).TrimEnd('\'),
    [System.IO.Path]::GetFullPath($userprofile_documents).TrimEnd('\'),
    [StringComparison]::OrdinalIgnoreCase
)) {

    # Delete old PowerShell profile directories recursively.
    $old_windows_powershell = "$userprofile_documents\WindowsPowerShell"
    $old_powershell = "$userprofile_documents\PowerShell"

    if (Test-Path $old_windows_powershell) {
        Write-Output "Deleting old PowerShell profile directory due to Known Folder Move: $old_windows_powershell"
        Remove-Item $old_windows_powershell -Recurse -Force
    }

    if (Test-Path $old_powershell) {
        Write-Output "Deleting old PowerShell profile directory due to Known Folder Move: $old_powershell"
        Remove-Item $old_powershell -Recurse -Force
    }
}
