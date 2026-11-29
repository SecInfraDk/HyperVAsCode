<#

    Pre Execution requirements.
    1. Download latest Windows Server 2025 install media.
        - Mount ISO, and copy content to "C:\Scripts\Downloads\Media"

    2. Get Drivers from Physical Node (Manufacture install, and export drivers)
        - Copy drivers to "C:\Scripts\Downloads\Drivers"


    This script will do the following.
    1. Extract Server Datacenter from WIM
    2. Add Required Drivers
    3. Add AutoUnattend.xml
    4. Add NODE setup script

    ToDo
    - Move Product Key to JSON

#>
#break

$ProductKey = "N6W6X-H4P77-RJYTG-W77HT-RRKXT"


# JSON directory Path
# ------------------------------------------------------------
Import-Module WebAdministration -ErrorAction Stop

$DefaultSite  = Get-ChildItem "IIS:\Sites" | Select-Object -First 1
$SiteName     = $DefaultSite.Name
$PhysicalPath = [Environment]::ExpandEnvironmentVariables($DefaultSite.physicalPath)

if ([string]::IsNullOrWhiteSpace($PhysicalPath) -or (-not (Test-Path -Path $PhysicalPath))) {
    throw "Invalid IIS physical path: $PhysicalPath"
}

$JSONRoot = Join-Path -Path $PhysicalPath -ChildPath "\Deployment\ConfigFiles"
if (-NOT (Test-Path -Path "$JSONRoot\JSON")) {
    throw "JSON Path not found"
    Start-Sleep -Seconds 9999
}


# Get HyperV and AZL node list
# ------------------------------------------------------------
$ExistingServers = (Get-ChildItem -Path "$JSONRoot\JSON" -Filter "*.json" | % { Get-Content $_.FullName | ConvertFrom-Json })
$Domains = $ExistingServers.JoinOptions.UserDNSDomain | Select-Object -Unique

if ($Domains.Count -gt 1) {
    $SelectedDomain = $Domains | Select-Object -Unique | Out-GridView -Title "Select AD domain where to join the server" -OutputMode Single
} else {
    $SelectedDomain = $Domains
}


# Variables
# ------------------------------------------------------------
$TemplatePath = "C:\Scripts\Temp\$($Nodes.name[0].Substring(0,2))-NODES"
$ShortPath = Split-Path -Path $TemplatePath -Leaf
$ISOFiles = "$(Split-Path -Path $TemplatePath)\ISO Files"
$MountPath = "C:\scripts\Temp\mount"

$DriverSource = "$($ENV:SystemDrive)\Scripts\Downloads\Drivers"


# Ensure all Directories exist.
# ------------------------------------------------------------
If (!(Test-Path -Path $TemplatePath)) {
    New-Item -Path $TemplatePath -ItemType Directory | Out-Null
}
If (!(Test-Path -Path $ISOFiles)) {
    New-Item -Path $ISOFiles -ItemType Directory | Out-Null
}
If (!(Test-Path -Path $MountPath)) {
    New-Item -Path $MountPath -ItemType Directory | Out-Null
}


# Find all instances of Install.Wim om THIS computer.
# ------------------------------------------------------------
$FoundImages = (Get-ChildItem -Path "$($ENV:SystemDrive)\scripts" -Recurse -filter "install.wim" -ErrorAction SilentlyContinue).FullName
$FoundImages = $FoundImages | Where {$_ -notlike "*$TemplatePath*"}


if ($FoundImages.Count -gt 1) {

    $Images = @()
    Foreach ($Image in $FoundImages) {

        $ImageInfo = Get-WindowsImage -ImagePath $Image | Select-Object -Property ImageIndex, ImageName
        $ImageData = $ImageInfo | % { [PSCustomObject]@{ Name = $_.ImageName;  Index = $_.ImageIndex; Path = $Image } }
        $Images += $ImageData

    }
    $SelectedImage = $Images | Out-GridView -OutputMode Single

} else {
    $ImageInfo = Get-WindowsImage -ImagePath $FoundImages | Select-Object -Property ImageIndex, ImageName | Out-GridView -OutputMode Single
    $SelectedImage = $ImageInfo | % { [PSCustomObject]@{ Name = $_.ImageName;  Index = $_.ImageIndex; Path = $FoundImages } }
}


# Copy Installation files.
# ------------------------------------------------------------
Copy-Item -Path "$(Split-Path (Split-Path $SelectedImage.path))\*" -Destination $TemplatePath -Recurse -Exclude @("*install.wim*") -Force


# Copy Startup Scripts
# ------------------------------------------------------------
if (!(Test-Path -Path "$TemplatePath\Sources\`$OEM`$\`$1\Scripts")) {
    New-Item -Path "$TemplatePath\Sources\`$OEM`$\`$1\Scripts" -ItemType Directory | Out-Null
}
# TODO
Copy-Item "C:\Scripts\PrepHPVNode.ps1" -Destination "$TemplatePath\Sources\`$OEM`$\`$1\Scripts" -Force
Copy-Item "C:\Scripts\CleanHPVNode.ps1" -Destination "$TemplatePath\Sources\`$OEM`$\`$1\Scripts" -Force


# Extract Server WIM
# ------------------------------------------------------------
if (Test-Path -Path "$TemplatePath\Sources\Install.wim") {
    Remove-Item -Path "$TemplatePath\Sources\Install.wim" -Force
}
if (!(Test-Path -Path "$TemplatePath\Sources\Install.wim")) {
    Export-WindowsImage -SourceImagePath $($SelectedImage.Path) -SourceIndex $($SelectedImage.Index) -DestinationImagePath "$TemplatePath\Sources\Install.wim" -DestinationName $($SelectedImage.Name) | Out-Null
} else {
    throw "Install wim still exists"
}


# Mount Image
# ------------------------------------------------------------
(Get-Item "$TemplatePath\sources\Install.wim").IsReadOnly = $false
Mount-WindowsImage -ImagePath "$TemplatePath\Sources\Install.wim" -Index 1 -Path $MountPath | Out-Null


# Find OEM drivers.
# ------------------------------------------------------------
$FoundDrivers = Get-ChildItem $DriverSource -Recurse -Filter "*.inf" -File -ErrorAction SilentlyContinue |
    Where-Object {
        $_.FullName -like "*2K25*" -and
        $_.FullName -like "*amd*" -and
        $_.Name -notin @("pvpanic-pci.inf", "smbus.inf")
    } | Select-Object -Unique


# Add Drivers to Install.WIM
# ------------------------------------------------------------
$FoundDrivers | foreach { Add-WindowsDriver -Path $MountPath -Driver $_.FullName } | Out-Null


# Set PowerConfig
# ------------------------------------------------------------
## ??? Registry ???


# Enable Hyper-V.
# ------------------------------------------------------------
Get-WindowsOptionalFeature -Path $MountPath -FeatureName *Hyper-V* | ForEach-Object {
    Try {
        Enable-WindowsOptionalFeature -Path $MountPath -FeatureName $_.FeatureName -All -ErrorAction Stop | Out-Null
    } Catch {
        Write-Verbose "Skipping feature $($_.FeatureName): $_"
    }
}



# Enable Clustering.
# ------------------------------------------------------------
#if ($Nodes.Name[0] -like "AZ*") {
    Get-WindowsOptionalFeature -Path $MountPath -FeatureName *Cluster* | ForEach-Object {
        Try {
            Enable-WindowsOptionalFeature -Path $MountPath -FeatureName $_.FeatureName -All -ErrorAction Stop | Out-Null
        } Catch {
            Write-Verbose "Skipping feature $($_.FeatureName): $_"
        }
    }
#}


# Save image
# ------------------------------------------------------------
Dismount-WindowsImage -Path $MountPath -Save | Out-Null


# Add Storage Drivers to BOOT.wim
# ------------------------------------------------------------
(Get-Item "$TemplatePath\sources\boot.wim").IsReadOnly = $false
Mount-WindowsImage -ImagePath "$TemplatePath\sources\boot.wim" -Index 2 -Path $MountPath | Out-Null
$FoundDrivers | Where {$_.name -match "vioscsi|viostor"} | foreach { Add-WindowsDriver -Path $MountPath -Driver $_.fullname } | Out-Null


# Save Boot image
# ------------------------------------------------------------
Dismount-WindowsImage -Path $MountPath -Save | Out-Null


# Import modules
# ------------------------------------------------------------
# Import required module.
# ------------------------------------------------------------
# TODO: RepoMigration
# Replace the legacy URL with SecInfraDK/InfraModules.
# Target file: Modules/New-Unattend/Public/New-Unattend.ps1
$Script = Invoke-RestMethod -Uri "https://raw.githubusercontent.com/SecInfraDk/InfraModules/refs/heads/main/Modules/New-Unattend/Public/New-Unattend.ps1" -ErrorAction Stop -UseBasicParsing
$script.TrimStart([char]0xFEFF) | Invoke-Expression

$Script = Invoke-RestMethod -Uri "https://raw.githubusercontent.com/SecInfraDk/InfraModules/refs/heads/main/Modules/New-ISOFile/Public/New-ISOFile.ps1" -ErrorAction Stop -UseBasicParsing
$script.TrimStart([char]0xFEFF) | Invoke-Expression


foreach ($Node in $Nodes[0]) {

    $ServerData = $MasterConfig | Where {$_.Name -eq $Node.Name}

    # Update Domain Value
    # TODO : Find Domains...
    # ------------------------------------------------------------
    if ($ServerData.DomainName -ne $null) {
        $ServerData.DomainName = $SelectedDomain

        # Update Domain Join values
        # ------------------------------------------------------------
        $ServerData.JoinOptions.UserDNSDomain = $ExistingServers[0].JoinOptions.UserDNSDomain
        $ServerData.JoinOptions.UserDomain    = $ExistingServers[0].JoinOptions.UserDomain
        $ServerData.JoinOptions.Password      = $ExistingServers[0].JoinOptions.Password
    }


    # Add AutoUnattend
    # [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes("& `"C:\Scripts\PrepHPVNode.ps1`""))
    # ------------------------------------------------------------
    if (Test-Path -Path $TemplatePath) {

        # Todo - Add Startup script
        New-Unattend -ComputerName $ServerData.Name -ProductKey $ProductKey `
            -FirstLogonCommands @(
                [PSCustomObject]@{ Name = "Run Scripts";  Command = "PowerShell -NoProfile -ExecutionPolicy Bypass -EncodedCommand JgAgACIAQwA6AFwAUwBjAHIAaQBwAHQAcwBcAFAAcgBlAHAASABQAFYATgBvAGQAZQAuAHAAcwAxACIA" }
            ) | Out-File "$TemplatePath\AutoUnattend.xml" -Encoding utf8 -Force
    }

    # Save Node Config
    # ------------------------------------------------------------
    $ServerData | ConvertTo-Json | Out-File -FilePath "$TemplatePath\Sources\`$OEM`$\`$1\Scripts\node.json"


    # Read Autologin Admin Password
    # ------------------------------------------------------------
    [XML]$Unattended = Get-Content -Path "$TemplatePath\AutoUnattend.xml"
    $AdminPass = (($Unattended.unattend.settings| ? {$_.pass -eq "oobeSystem"}).component | Where {$_.Name -like "*Setup"}).UserAccounts.AdministratorPassword.value

    Write-Output "-----------------------------------------------------------------"
    Write-Output ""
    Write-Output "Please take note of default credentials"
    Write-Output ""
    Write-Output "Date : $(Get-Date -Format 'dd/mm/yyyy')"
    Write-Output "Server Name : $($Node.Node)"
    Write-Output "Default Username : Administrator"
    Write-Output "Default Password : $AdminPass"
    Write-Output ""
    Write-Output "-----------------------------------------------------------------"
    
    
    # Make ISO
    # ------------------------------------------------------------ 
    #New-ISOFile -source "HV-NODES" -destinationIso "$($Node)-2025DC.iso" -bootFile "HV-NODES\efi\microsoft\boot\efisys.bin" -title "$($Node)-2025DC" -force
    if (Test-Path -Path $ISOFiles) {
        New-ISOFile -source $TemplatePath -destinationIso "$ISOFiles\$($Node.Node).iso" -bootFile "$TemplatePath\efi\microsoft\boot\efisys_noprompt.bin" -title "$($Node.Node)" -force
    }

}
