<#

    Create Windows Server refrence WIMs

#>
Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process -Force


# Where to save the VHDx files.
# ------------------------------------------------------------
$VHDXPath  = "C:\Scripts\Temp\Template"


# Create Template directory
# ------------------------------------------------------------
if (!(Test-Path $VHDXPath)) {
    New-Item -Path $VHDXPath -ItemType Directory | Out-Null
}


# Import Shared modules
# ------------------------------------------------------------
# Rember to update the PATH
Get-ChildItem -Path "C:\Scripts\" -Recurse -File -Filter "*.psm1" |
    ForEach-Object { Import-Module -Name $_.FullName -Force }


# Find all instances of Install.Wim om THIS computer.
# ------------------------------------------------------------
$FoundImages = (Get-ChildItem -Path "$($ENV:SystemDrive)\scripts\Downloads" -Recurse -filter "install.wim" -ErrorAction SilentlyContinue).FullName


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



# Create New VHDx
# ------------------------------------------------------------

$VHDFileName = $SelectedImage.name -replace("^Windows\s+|\s+Evaluation\s+\(Desktop Experience\)$", "") -replace("\s+", "_")
#$VHDFileName = $SelectedImage.name -replace("\s+Evaluation\s+\(Desktop Experience\)$", "")
$VHDXFile = Join-Path -Path $VHDXPath -ChildPath $($VHDFileName + ".vhdx")

if (!(Test-Path $VHDXFile)) {

    
    "create vdisk file=`"$VHDXFile`" maximum=20480 type=expandable" | Out-File "$($ENV:Temp)\NewVhd.txt" -Encoding ascii
    & diskpart /s "$($ENV:Temp)\NewVhd.txt" | Out-Null
    
    if (!(Test-Path $VHDXFile)) {
        throw "Virtual disk is not created"
    }

#	New-VHD -Path $VHDXFile -Dynamic -SizeBytes 20Gb | Out-Null
	Mount-DiskImage -ImagePath $VHDXFile

	$VHDXDisk = Get-DiskImage -ImagePath $VHDXFile | Get-Disk
	$VHDXDiskNumber = [string]$VHDXDisk.Number

	# Create Partitions
	Initialize-Disk -Number $VHDXDiskNumber -PartitionStyle GPT
    Get-Partition -DiskNumber $VHDXDiskNumber | Remove-Partition -Confirm:$false

    $VHDXDrive1 = New-Partition -DiskNumber $VHDXDiskNumber -GptType  "{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}" -AssignDriveLetter -Size 200Mb
    $VHDXDrive1 | Format-Volume -FileSystem FAT32 -NewFileSystemLabel System -Confirm:$false | Out-null
    $VHDXDrive2 = New-Partition -DiskNumber $VHDXDiskNumber -GptType "{e3c9e316-0b5c-4db8-817d-f92df00215ae}" -Size 16Mb
    $VHDXDrive3 = New-Partition -DiskNumber $VHDXDiskNumber -UseMaximumSize -AssignDriveLetter
    $VHDXDrive3 | Format-Volume -FileSystem NTFS -NewFileSystemLabel "Windows" -Confirm:$false | Out-null

    # Add Drive letters
    # ------------------------------------------------------------
    $VHDXDrive1 = Get-Partition -DiskNumber $VHDXDiskNumber -PartitionNumber $VHDXDrive1.PartitionNumber
    $VHDXVolume1 = [string]$VHDXDrive1.DriveLetter+":"

    $VHDXDrive3 = Get-Partition -DiskNumber $VHDXDiskNumber -PartitionNumber $VHDXDrive3.PartitionNumber
    $VHDXVolume3 = [string]$VHDXDrive3.DriveLetter+":"


	# Extract Server image, and apply to VHDx
    # ------------------------------------------------------------
	Expand-WindowsImage -ImagePath $SelectedImage.Path -Index $SelectedImage.Index -ApplyPath $VHDXVolume3\ -ErrorAction Stop -LogPath Out-Null


    # Apply BootFiles
    # ------------------------------------------------------------
    $BCDBoot = "$VHDXVolume3\Windows\System32\bcdboot.exe"

    & $BCDBoot "$VHDXVolume3\Windows" /s $VHDXVolume1 /f UEFI

    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Image BCDBoot failed. Trying host BCDBoot..."

        $BCDBoot = "$env:SystemRoot\System32\bcdboot.exe"

        & $BCDBoot "$VHDXVolume3\Windows" /s $VHDXVolume1 /f UEFI
    }

    if ($LASTEXITCODE -ne 0) {
        throw "BCDBoot failed with exit code 0x$('{0:X8}' -f ($LASTEXITCODE -band 0xFFFFFFFFL))"
    }



    # Add Default Unattend
    # ------------------------------------------------------------
    if (!(Test-Path -Path "$VHDXVolume3\Windows\Panther")) {
        New-Item -Path "$VHDXVolume3\Windows\Panther" -ItemType Directory | Out-Null
    }


    # Encode the FirstLogonCommands !
    # ------------------------------------------------------------
    $EncodedCommand = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes("& `"C:\Scripts\BootStrap.ps1`""))


    # Create Default Unattended
    # ------------------------------------------------------------
    New-Unattend -ComputerName "*" -FirstLogonCommands @(
            [PSCustomObject]@{ Name = "FirstBoot";  Command = "PowerShell -NoProfile -ExecutionPolicy Bypass -EncodedCommand $EncodedCommand" }
        ) | Out-File -FilePath "$VHDXVolume3\Windows\Panther\unattend.xml" -Encoding utf8
    #notepad "$VHDXVolume3\Windows\Panther\unattend.xml"
    [XML]$Unattended = Get-Content -Path "$VHDXVolume3\Windows\Panther\unattend.xml"
    #(($Unattended.unattend.settings| ? {$_.pass -eq "oobeSystem"}).component | Where {$_.Name -like "*Setup"}).AutoLogon | Select-Object Username,@{Label="Password"; Expression={$_.password.Value}}

    $AutoLogon = (($Unattended.unattend.settings| ? {$_.pass -eq "oobeSystem"}).component | Where {$_.Name -like "*Setup"}).AutoLogon

    Write-Output "-----------------------------------------------------------------"
    Write-Output ""
    Write-Output "Please take note of default credentials, might be needed for debugging"
    Write-Output ""
    Write-Output "Default Username : $($AutoLogon.Username)"
    Write-Output "Default Password : $($AutoLogon.Password.Value)"
    Write-Output ""
    Write-Output "-----------------------------------------------------------------"
   

    # Add Bootstrap Script
    # ------------------------------------------------------------
    if (!(Test-Path -Path "$VHDXVolume3\Scripts")) {
        New-Item -Path "$VHDXVolume3\Scripts" -ItemType Directory | Out-Null
    }


    Get-ChildItem -Path "C:\Scripts\" -Recurse -File -Filter "BootStrap.ps1" | Copy-Item -Destination "$VHDXVolume3\Scripts\"
    <#
    ISE "$VHDXVolume3\Scripts\BootStrap.ps1"
    #>

	Dismount-DiskImage -ImagePath $VHDXFile | Out-Null
}

