Set-StrictMode -Version 3.0
$ErrorActionPreference = "Stop"

$PSVersion = $PSVersionTable.PSVersion
$PSMajorVersion = $PSVersionTable.PSVersion.Major

# IsWindows does not exist on PowerShell Desktop 5.1
if (-not (Get-Variable -Name IsWindows -ErrorAction SilentlyContinue)) {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidAssignmentToAutomaticVariable', '', Justification = 'Provide IsWindows compatibility with Windows PowerShell 5.1')]
    $IsWindows = $PSVersionTable.PSEdition -eq 'Desktop'
}

$XdgDataHome = if ($env:XDG_DATA_HOME) { $env:XDG_DATA_HOME } else { [IO.Path]::Combine($HOME, '.local', 'share') }

if ($IsWindows) {
    # Windows: custom directory to avoid OneDrive
    # Separate module directories for Windows PowerShell 5.1 and PowerShell 7.
    $userModulePath = Join-Path $XdgDataHome "powershell\$PSMajorVersion\Modules"
} else {
    $userModulePath = Join-Path $$XdgDataHome "powershell\Modules"
}

# Create local module directory.
New-Item -Path $userModulePath -ItemType Directory -Force | Out-Null

Write-Output "PSModulePath: $env:PSModulePath"
Write-Output "Installing PowerShell resources: PSVersion=${PSVersion}, userModulePath=${userModulePath}"

if ($IsWindows) {
    Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope Process

    # Remove OneDrive/local Documents module paths from PSModulePath.
    $documents = [Environment]::GetFolderPath('MyDocuments')

    $excludedModulePaths = @(
        (Join-Path $documents 'PowerShell\Modules'),
        (Join-Path $documents 'WindowsPowerShell\Modules'),
        $userModulePath
    )

    $modulePaths = @(
        foreach ($path in ($env:PSModulePath -split ';')) {
            if ([string]::IsNullOrWhiteSpace($path)) {
                continue
            }

            $normalizedPath = [System.IO.Path]::GetFullPath($path).TrimEnd('\')

            if ($normalizedPath -notin $excludedModulePaths) {
                $normalizedPath
            }
        }
    )

    # Local modules first, followed by remaining system paths.
    $env:PSModulePath = (@($userModulePath) + $modulePaths | Select-Object -Unique) -join ';'

    # Powershell Core comes with PSResourceGet installed
    # PowerShell Desktop (version 5.1) requires an installation
    if ($PSVersion.Major -eq 5) {
        $PSResourceGet = Get-Module Microsoft.PowerShell.PSResourceGet -ListAvailable
        if (-not $PSResourceGet) {
            Write-Output "Install/update Microsoft.PowerShell.PSResourceGet in $userModulePath"
            Save-Module -Name "Microsoft.PowerShell.PSResourceGet" -Path $userModulePath -Repository PSGallery
        }
        Import-Module Microsoft.PowerShell.PSResourceGet -Force
    }
}

# Trust PSGallery for PowerShellGet
if (Get-Command Get-PSRepository -ErrorAction SilentlyContinue) {
    if (-not ((Get-PSRepository -Name "PSGallery" -ErrorAction SilentlyContinue).InstallationPolicy -eq "Trusted")) {
        Write-Output "Trust PSGallery for PowerShellGet"
        Set-PSRepository -Name 'PSGallery' -InstallationPolicy Trusted
    }
}

# Trust PSGallery for PSResourceGet
if (-not ((Get-PSResourceRepository -Name "PSGallery" -ErrorAction SilentlyContinue).Trusted)) {
    Write-Output "Trust PSGallery for PSResourceGet"
    Set-PSResourceRepository -Name "PSGallery" -Trusted
}

# version ranges do not work yet, so we have to specify 1.23 for PSScriptAnalyzer
# https://github.com/PowerShell/PSResourceGet/issues/1776
$requiredResources = @{
    "PSScriptAnalyzer" = @{
        Version = '[1.25,)'
        Repository = 'PSGallery'
    }
    "PSReadLine" = @{
        Version = '[2.4.5,)'
        Repository = 'PSGallery'
    }
}

if ($IsWindows) {
    $requiredResources += @{
        "WslInterop" = @{
            Version = '[0.4.1,)'
            Repository = 'PSGallery'
        }
        "Microsoft.Windows.Developer" = @{
            Version = '[0.2,)'
            Repository = 'PSGallery'
            Prerelease = $true
        }

        "Microsoft.WinGet.Client" = @{
            Version = '[1.29.280,)'
            Repository = 'PSGallery'
        }
    }
}

# Install resources into the local module directory.
# https://github.com/PowerShell/PSResourceGet/issues/1494#issuecomment-3864812030
# https://github.com/PowerShell/PowerShell/pull/26509
foreach ($item in $requiredResources.GetEnumerator()) {
    $name = $item.Key
    $version = $item.Value.Version
    $params = $item.Value

    # Check if the package is already installed in local module directory with the required version
    $r = Get-InstalledPSResource -Name $name -Version $version -Path $userModulePath -ErrorAction SilentlyContinue
    if (-not $r) {
        Write-Output "Installing $name version $version into $userModulePath"
        if ($IsWindows) {
            # Using 'Save-PSResource -IncludeXml' ensures Get-InstalledPSResource is able to detect the resources
            Save-PSResource -Name $name -Path $userModulePath -TrustRepository -IncludeXml @params
        } else {
            # PowerShell Core on Linux only
            Install-PSResource -Name $name -Scope CurrentUser @params -Reinstall
        }
    } else {
        $currentVersion = $r.Version
        Write-Output "Skipped installing $name version $version, currentVersion=$currentVersion - is already installed"
    }
}
