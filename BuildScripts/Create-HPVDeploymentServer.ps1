<# 

    Create Deployment server localy with.
    4 vCpu
    8Gb Ram
    100Gb Drive for OS and Scripts

    Auto Download Server 2025 Eval.
    https://software-static.download.prss.microsoft.com/dbazure/888969d5-f34g-4e03-ac9d-1f9786c66749/26100.1742.240906-0331.ge_release_svc_refresh_SERVER_EVAL_x64FRE_en-us.iso
    
    Start the VM and initiate Windows Installation.


    ToDo.
    - Check that HyperV is enabled on the Local Machine.

#>

# Verify Hyper-V is installed
# ------------------------------------------------------------
If ((Get-WindowsOptionalFeature -Online -FeatureName "Microsoft-Hyper-V-All").State -ne "Enabled") {
    Throw "Please activate Hyper-V and rerun the script"
}


# Verify Default Switch is created
# ------------------------------------------------------------
$Switch = (Get-VMSwitch -SwitchType External).name
if (-Not ($Switch)) {

    $NetAdapter = Get-NetAdapter | Where {$_.status -eq "UP" -and $_.name -notlike "*vEther*"}
    if ($NetAdapter.count -gt 1) {
        $NetAdapter = $NetAdapter | Out-GridView -Title "Select `"Uplink`" network adapter" -OutputMode Single
    }
    New-VMSwitch -Name "External Switch" -AllowManagementOS $true -NetAdapterName $NetAdapter.Name | Out-Null

    $Switch = (Get-VMSwitch -Name "External Switch").name

} else {

    if ($Switch.count -gt 1) {
        $Switch = $Switch | Out-GridView -Title "Select Switch to use" -OutputMode Single
    }

}


# Verify Free Disk Space.
# ------------------------------------------------------------
$PhysicalDisk = Get-PhysicalDisk
if ($PhysicalDisk.DeviceId.Count -gt 1) {
    $PhysicalDisk = $PhysicalDisk | Select-Object DeviceId, FriendlyName, MediaType, Size | Out-GridView -Title "Select Disk to use" -OutputMode Single
}
$Drive = $PhysicalDisk | Get-Disk | Get-Partition | Get-Volume | Where {$_.DriveLetter -ne $Null}
if ($Drive.SizeRemaining -lt 110Gb) {
    Throw "Not enough free space on the selected drive to complete this operation"
}


# Change Execution Policy
# ------------------------------------------------------------
#Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process -Force


# Import required module.
# ------------------------------------------------------------
# TODO: RepoMigration
$Script = Invoke-RestMethod -Uri "https://raw.githubusercontent.com/SecInfraDk/InfraModules/refs/heads/main/Modules/New-Unattend/Public/New-Unattend.ps1" -ErrorAction Stop -UseBasicParsing
$script.TrimStart([char]0xFEFF) | Invoke-Expression

$Script = Invoke-RestMethod -Uri "https://raw.githubusercontent.com/SecInfraDk/InfraModules/refs/heads/main/Modules/New-ISOFile/Public/New-ISOFile.ps1" -ErrorAction Stop -UseBasicParsing
$script.TrimStart([char]0xFEFF) | Invoke-Expression

#$Script = Invoke-RestMethod -Uri "https://raw.githubusercontent.com/SecInfraDk/InfraModules/refs/heads/main/Modules/New-ISOFile/Public/New-Password.ps1" -ErrorAction Stop -UseBasicParsing
#$script.TrimStart([char]0xFEFF) | Invoke-Expression


# Name of the "Master" VM
# ------------------------------------------------------------
$VMName     = "DCDS-02"
$SelectedOS = "2025"


# Path to PVE scripts and Functions.
# ------------------------------------------------------------
$TempPath = "C:\VMData\Temp"


# Create Required folders
# ------------------------------------------------------------
If (-Not (Test-Path "$TempPath")) {
    New-Item -Path "$TempPath" -ItemType Directory | Out-Null
}


# Download Windows Server EVAL Isos
# ------------------------------------------------------------
if (!(Test-Path -Path "$TempPath\$SelectedOS.iso")) {
    $Response = Invoke-WebRequest -Uri "https://www.microsoft.com/en-us/evalcenter/download-windows-server-$SelectedOS" -UseBasicParsing
#    $DownloadUrl = ($response.Links | Where { $_.'aria-label' -like "*ISO*en-US*" }).href

    $DownloadUrl = $response.Links | Where { $_.outerHTML -like "*ISO*(en-US)*" }

    if ($DownloadUrl.outerHTML -match '(?<name>Windows\s+Server\s+20\s*\d{2}(?:\s+Preview)?)\s+ISO\b') {
        $IsoName = ($Matches['name'] -replace '(?<=\d)\s+(?=\d)', '') -replace '\s+', ' '
    }

    Invoke-WebRequest -Uri $DownloadUrl.href -OutFile "$TempPath\$IsoName.iso"
}


    # TODO: RepoMigration
    # Replace the legacy URL with SecInfraDK/InfraModules.
    # Target file: Modules/New-Unattend/Public/New-Unattend.ps1

    # Add Default Unattend
    # ------------------------------------------------------------
    if (!(Test-Path -Path "$TempPath\Unattend")) {
        New-Item -Path "$TempPath\Unattend" -ItemType Directory | Out-Null
    }

    if (-NOT (Test-Path -Path "$TempPath\Unattend\Scripts" )) {
        New-Item -Path "$TempPath\Unattend\Scripts" -Itemtype Directory | Out-Null
    }
    Invoke-RestMethod -Uri "https://raw.githubusercontent.com/SecInfraDk/InfraAsCode/refs/heads/main/BuildScripts/Applications/DeploymentServer/Prep-DeploymentServer.ps1" `
        -ErrorAction Stop -UseBasicParsing -OutFile "$TempPath\Unattend\Scripts\Prep-DeploymentServer.ps1"

    $EncodedCommandCopy = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes("mkdir -Path `"`$(`$ENV:SystemDrive)\Scripts`"; Get-Volume | Where {`$_.DriveType -eq `"CD-Rom`"} | % { if (Test-Path -Path `"`$(`$_.DriveLetter):\Scripts`") { GCI -Path `"`$(`$_.DriveLetter):\Scripts`" | % { Copy -Path `$(`$_.FullName) -Destination `"`$(`$ENV:SystemDrive)\Scripts`" -Force }}}; GCI -Path `"`$(`$ENV:SystemDrive)\Scripts`" -Recurse | % {`$_.IsReadOnly = `$false}"))
    $EncodedCommandRunOnce = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes("& `"C:\Scripts\Prep-DeploymentServer.ps1`""))

    $StartUpCommands = @(
        [PSCustomObject]@{ Name = "Run Scripts";  Command = "PowerShell -NoProfile -ExecutionPolicy Bypass -EncodedCommand $EncodedCommandCopy" }
        [PSCustomObject]@{ Name = "Run Scripts";  Command = "PowerShell -NoProfile -ExecutionPolicy Bypass -EncodedCommand $EncodedCommandRunOnce" }
    )

    New-Unattend -ComputerName $VMName -FirstLogonCommands $StartUpCommands | Out-File -FilePath "$TempPath\Unattend\AutoUnattend.xml" -Encoding utf8
    [XML]$XMLData = Get-Content -Path "$TempPath\Unattend\AutoUnattend.xml"

    $AdminPass = (($XMLData.unattend.settings| ? {$_.pass -eq "oobeSystem"}).component | Where {$_.Name -like "*Setup"}).UserAccounts.AdministratorPassword.value

    Write-Output "-----------------------------------------------------------------"
    Write-Output ""
    Write-Output "Please take note of default credentials"
    Write-Output ""
    Write-Output "Default Username : Administrator"
    Write-Output "Default Password : $AdminPass"
    Write-Output ""
    Write-Output "-----------------------------------------------------------------"



#region XML Unattend modifications

# Define Namespaces
# ------------------------------------------------------------
$NS  = $XMLData.DocumentElement.NamespaceURI
$WCMNS = "http://schemas.microsoft.com/WMIConfig/2002/State"


# Helper Functions.
# ------------------------------------------------------------
function New-XmlEl {
    param($Name, $Value = $null)
    $EL = $XMLData.CreateElement($Name, $NS)
    if ($Value) { [void]($EL.InnerText = $Value) }
    return $EL
}

function New-XmlElWcm {
    param($Name)
    $EL = $XMLData.CreateElement($Name, $NS)
    [void]($EL.SetAttribute("action", $WCMNS, "add"))
    return $EL
}

function New-XmlElWcm2 {
    param($Name, $KeyValue)
    $EL = $XMLData.CreateElement($Name, $NS)
    [void]($EL.SetAttribute("action", $WCMNS, "add"))
    [void]($EL.SetAttribute("keyValue", $WCMNS, $KeyValue))
    return $EL
}


# Get the Microsoft-Windows-Setup component in windowsPE pass
# - DiskConfiguration and ImageInstall
# ------------------------------------------------------------
$Component = ($XMLData.unattend.settings | Where { $_.pass -eq "windowsPE" }).component | Where { $_.name -eq "Microsoft-Windows-Setup" }


# DiskConfiguration
# ------------------------------------------------------------
$DiskConfig = New-XmlEl "DiskConfiguration"

$Disk = New-XmlElWcm "Disk"
$Disk.AppendChild((New-XmlEl "DiskID" "0")) | Out-Null
$Disk.AppendChild((New-XmlEl "WillWipeDisk" "true")) | Out-Null

# CreatePartitions
# ------------------------------------------------------------
$CreateParts = New-XmlEl "CreatePartitions"

$CP1 = New-XmlElWcm "CreatePartition"
$CP1.AppendChild((New-XmlEl "Order" "1")) | Out-Null
$CP1.AppendChild((New-XmlEl "Type" "EFI")) | Out-Null
$CP1.AppendChild((New-XmlEl "Size" "100")) | Out-Null

$CP2 = New-XmlElWcm "CreatePartition"
$CP2.AppendChild((New-XmlEl "Order" "2")) | Out-Null
$CP2.AppendChild((New-XmlEl "Type" "MSR")) | Out-Null
$CP2.AppendChild((New-XmlEl "Size" "128")) | Out-Null

$CP3 = New-XmlElWcm "CreatePartition"
$CP3.AppendChild((New-XmlEl "Order" "3")) | Out-Null
$CP3.AppendChild((New-XmlEl "Type" "Primary")) | Out-Null
$CP3.AppendChild((New-XmlEl "Extend" "true")) | Out-Null

$CreateParts.AppendChild($CP1) | Out-Null
$CreateParts.AppendChild($CP2) | Out-Null
$CreateParts.AppendChild($CP3) | Out-Null

# ModifyPartitions
# ------------------------------------------------------------
$ModifyParts = New-XmlEl "ModifyPartitions"

$MP1 = New-XmlElWcm "ModifyPartition"
$MP1.AppendChild((New-XmlEl "Order" "1")) | Out-Null
$MP1.AppendChild((New-XmlEl "PartitionID" "1")) | Out-Null
$MP1.AppendChild((New-XmlEl "Format" "FAT32")) | Out-Null
$MP1.AppendChild((New-XmlEl "Label" "System")) | Out-Null

$MP2 = New-XmlElWcm "ModifyPartition"
$MP2.AppendChild((New-XmlEl "Order" "2")) | Out-Null
$MP2.AppendChild((New-XmlEl "PartitionID" "2")) | Out-Null

$MP3 = New-XmlElWcm "ModifyPartition"
$MP3.AppendChild((New-XmlEl "Order" "3")) | Out-Null
$MP3.AppendChild((New-XmlEl "PartitionID" "3")) | Out-Null
$MP3.AppendChild((New-XmlEl "Format" "NTFS")) | Out-Null
$MP3.AppendChild((New-XmlEl "Label" "Windows")) | Out-Null
$MP3.AppendChild((New-XmlEl "Letter" "C")) | Out-Null

$ModifyParts.AppendChild($mp1) | Out-Null
$ModifyParts.AppendChild($mp2) | Out-Null
$ModifyParts.AppendChild($mp3) | Out-Null

$Disk.AppendChild($CreateParts) | Out-Null
$Disk.AppendChild($ModifyParts) | Out-Null

$DiskConfig.AppendChild($Disk) | Out-Null

# Append DiskConfiguration to the component
# ------------------------------------------------------------
$Component.AppendChild($diskConfig) | Out-Null


# ImageInstall
# ------------------------------------------------------------
$ImageInstall = New-XmlEl "ImageInstall"

$OSImage = New-XmlEl "OSImage"

$InstallFrom = New-XmlEl "InstallFrom"

$MetaData = New-XmlElWcm "MetaData"
$MetaData.AppendChild((New-XmlEl "Key" "/IMAGE/INDEX")) | Out-Null
$MetaData.AppendChild((New-XmlEl "Value" "2")) | Out-Null

$InstallFrom.AppendChild($MetaData) | Out-Null

$InstallTo = New-XmlEl "InstallTo"
$InstallTo.AppendChild((New-XmlEl "DiskID" "0")) | Out-Null
$InstallTo.AppendChild((New-XmlEl "PartitionID" "3")) | Out-Null

$OSImage.AppendChild($InstallFrom) | Out-Null
$OSImage.AppendChild($InstallTo) | Out-Null

$ImageInstall.AppendChild($OSImage) | Out-Null

# Append after DiskConfiguration
# ------------------------------------------------------------
$Component.AppendChild($ImageInstall) | Out-Null


# Save the upadted XML
# ------------------------------------------------------------
$XMLData.Save("$TempPath\Unattend\AutoUnattend.xml")

<# --- XML Unattend modifications --- #>
#endregion




# Create Unattended ISO
# ------------------------------------------------------------
$null = New-ISOFile -source "$TempPath\Unattend" -destinationIso "$TempPath\$VMName.iso" -force


# Create VM
# ------------------------------------------------------------
New-VM -Name $VMName -Generation 2 -MemoryStartupBytes 2Gb -NoVHD -Path "C:\VMData" -SwitchName $Switch | Out-Null
Set-VMMemory -VMName $VMName -DynamicMemoryEnabled $true -MaximumBytes 8Gb -MinimumBytes 1Gb -StartupBytes 2Gb
SET-VMProcessor -VMName $VMName -Count 4 ## -ExposeVirtualizationExtensions $true
$VMPath = (Get-VM -Name $VMName).path
$OSVHDxFile = "$VMPath\Virtual Hard Disks\$($VMName)_Disk_0.vhdx"

New-Item -ItemType directory -Path "$VMPath\Virtual Hard Disks" | Out-Null
#Move-Item -Path $VHDXFile -Destination $OSVHDxFile
New-VHD -Path $OSVHDxFile -SizeBytes 127Gb -Dynamic
Add-VMHardDiskDrive -VMName $VMName -ControllerNumber 0 -ControllerLocation 0 -Path $OSVHDxFile

Set-VM -Name $VMName -CheckpointType Disabled


Add-VMDvdDrive -VMName $VMName -ControllerNumber 0 -ControllerLocation 1 -Path "$TempPath\$VMName.iso"
Add-VMDvdDrive -VMName $VMName -ControllerNumber 0 -ControllerLocation 2 -Path "$TempPath\$IsoName.iso"


$WinISO = (Get-VMFirmware -VMName $VMName).BootOrder | Where {$_.Device.path -eq "$TempPath\$IsoName.iso"}
Set-VMFirmware -VMName $VMName -FirstBootDevice $WinISO


# Start VMConnect
# ------------------------------------------------------------
$VMConnect = Start-Process -FilePath "vmconnect.exe" -ArgumentList "localhost", $VMName -PassThru


# Start Deployment Server
# ------------------------------------------------------------
Start-VM -Name $VMName


# Send key to VMConnect window
# ------------------------------------------------------------
$WShell = New-Object -ComObject WScript.Shell

for ($i = 0; $i -lt 5; $i++) {
    if ($WShell.AppActivate($VMConnect.Id)) {
        $WShell.SendKeys("a")
    }

    Start-Sleep -Seconds 2
}




# Get VM IP if needed for RDP
# ------------------------------------------------------------
for ($i=0; $i -lt 10000; $i++) {

    $IPv4Address = (Get-VMNetworkAdapter -VMName $VMName | Where {$_.SwitchName -eq $Switch}).IPAddresses | `
                        Where-Object { $_ -match '^(?:[0-9]{1,3}\.){3}[0-9]{1,3}$' }

    if (-NOT ($IPv4Address)) {
        Write-Host "." -NoNewline
        Start-Sleep -Seconds 10
    } else {
        Break
    }
}


# Convert Username and Password to Credential
# ------------------------------------------------------------
$securePassword = ConvertTo-SecureString -String $AdminPass -AsPlainText -Force
$credential = [pscredential]::new("$VMName\Administrator", $securePassword)


# Get RDP Cert From VM
# ------------------------------------------------------------
$sha256Hex = Invoke-Command -VMName $VMName -Credential $credential -ErrorAction Stop -ScriptBlock {
    $listener = Get-CimInstance -Namespace 'root\cimv2\TerminalServices' -ClassName Win32_TSGeneralSetting -Filter "TerminalName = 'RDP-tcp'" -ErrorAction Stop

    $certificate = Get-ChildItem -Path 'Cert:\LocalMachine\Remote Desktop', 'Cert:\LocalMachine\My' |
        Where-Object { $_.Thumbprint -eq $listener.SSLCertificateSHA1Hash } |
            Select-Object -First 1

    if (-not $certificate) {
        throw 'RDP-listenerens certifikat blev ikke fundet.'
    }

    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        [BitConverter]::ToString($sha256.ComputeHash($certificate.RawData))
    }
    finally {
        $sha256.Dispose()
    }
}

$certHash = [byte[]]@(
    $sha256Hex -split '-' | ForEach-Object { [Convert]::ToByte($_, 16) }
)

$rdpKey = "HKCU:\Software\Microsoft\Terminal Server Client\Servers\$ipv4Address"

if (-not (Test-Path -LiteralPath $rdpKey)) {
    New-Item -Path $rdpKey -Force -ErrorAction Stop | Out-Null
}

# Save Cert Hash in Registry
# ------------------------------------------------------------
New-ItemProperty -LiteralPath $rdpKey -Name 'CertHash' -PropertyType Binary -Value $certHash -Force -ErrorAction Stop | Out-Null


# Create Saved Credentials
# ------------------------------------------------------------
$target = "TERMSRV/$ipv4Address"
& cmdkey.exe "/generic:$target" "/user:$VMName\Administrator" "/pass:$AdminPass"


# Auto Connect
# ------------------------------------------------------------
& mstsc.exe "/v:$ipv4Address"
