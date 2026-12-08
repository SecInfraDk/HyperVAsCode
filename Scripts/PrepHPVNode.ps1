<#

    Auto Configure Hyper-V Fabric Node

#>


# Cleanup System drive
# ------------------------------------------------------------
if (Test-Path -Path "$($ENV:SystemDrive)\Windows.old") {
    Remove-Item -Path "$($ENV:SystemDrive)\Windows.old" -Recurse -Force
}


# Get Deployment Server Connection information
# ------------------------------------------------------------
$DeploymentServer = Get-ChildItem -Path "$($env:SystemDrive)\Scripts" -Recurse -Include "DeploymentServer.json" | `
    Get-Content | ConvertFrom-Json


# Get Server Configuration file
# ------------------------------------------------------------
$ServerConfigFile = "$($env:SystemDrive)\Scripts\$($env:COMPUTERNAME).JSON"
$MacAddresses = Get-NetAdapter -Physical | Where {$_.Status -eq "UP"} | Select-Object MacAddress
$MacAddresses.MacAddress | Foreach {
    try {
        Invoke-WebRequest -Uri "http://$($DeploymentServer.IPv4Address)/deployment/ConfigFiles/JSON/$($_).JSON" -UseBasicParsing -OutFile $ServerConfigFile -ContentType JSON
    }
    catch { }

    if (Test-Path -Path $ServerConfigFile) {
        $ServerData = Get-Content -path $ServerConfigFile | ConvertFrom-Json
        break
    }
}


# Start local DSC configuration for Windows Features
# ------------------------------------------------------------
$DscPath = "$env:ProgramData\FabricBootstrap\DSC"

New-Item -Path $DscPath -ItemType Directory -Force | Out-Null

# Generate DSC configuration from the requested server roles.
# JSON contains only the feature names; DSC owns installation state.
Configuration FabricServerRoles {

    Import-DscResource -ModuleName PSDesiredStateConfiguration

    Node localhost {
    
        foreach ($FeatureName in @($ServerData.Roles | ForEach-Object { $_.Name })) {

            WindowsFeature $FeatureName {
                Name   = $FeatureName
                Ensure = 'Present'
            }
        }

    }
}

[DSCLocalConfigurationManager()]
Configuration FabricDSCLCM {

    Node localhost {

        Settings {
            RefreshMode                    = 'Push'                  # Use local DSC Config
            ConfigurationMode              = 'ApplyAndAutoCorrect'   # Reinstall missing roles and featuers
            ConfigurationModeFrequencyMins = 30                      # Check every 30 min
            RefreshFrequencyMins           = 30                      # 
            RebootNodeIfNeeded             = $true                   # 
            ActionAfterReboot              = 'ContinueConfiguration' # 
        }
    }
}

FabricDSCLCM -OutputPath $DscPath
Set-DscLocalConfigurationManager -Path $DscPath -Force

# Compile configuration and submit it to the local DSC engine.
FabricServerRoles -OutputPath $DscPath | Out-Null

Start-DscConfiguration -Path $DscPath -Force



# Verify NO interface have the Management IP Address
# ------------------------------------------------------------
Get-NetIPAddress -AddressFamily IPv4 | ForEach-Object {
    if ( ($_.IPAddress -eq $ServerData.Network.IPv4Address) -and (-NOT ($_.InterfaceAlias -like "vEthernet*"))) {
        Remove-NetIPAddress -InterfaceIndex $_.InterfaceIndex -Confirm:$false
    }
}


# Calculate IP Prefix
# ------------------------------------------------------------
$IPPrefix = ( ($ServerData.Network.SubnetMask -split '\.' | ForEach-Object { [Convert]::ToString([int]$_, 2).PadLeft(8, '0') } ) -join '' -replace '0', '').Length


If ($ServerData.Network.Compute) {
    $MGMTName = "Management"
} Else {
    $MGMTName = "MGMTCompute"
}


# Rename MGMT-Compute Adapters
# ------------------------------------------------------------
$Mgmt01 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq ($ServerData.Network.PhysicalAddress[0] -replace("[:-]","-"))}
if ($Mgmt01.ifIndex) {
    Rename-NetAdapter -Name $Mgmt01.Name -NewName $($MGMTName + "01")

    if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Mgmt01.PnPDeviceID)").FriendlyName -ne "MGMT Uplink Interface 1") {
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Mgmt01.PnPDeviceID)" -Name "FriendlyName" -Value "MGMT Uplink Interface 1"
    }
}


$Mgmt02 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq ($ServerData.Network.PhysicalAddress[1] -replace("[:-]","-"))}
if ($Mgmt02.ifIndex) {
    Rename-NetAdapter -Name $Mgmt02.Name -NewName $($MGMTName + "02")

    if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Mgmt02.PnPDeviceID)").FriendlyName -ne "MGMT Uplink Interface 2") {
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Mgmt02.PnPDeviceID)" -Name "FriendlyName" -Value "MGMT Uplink Interface 2"
    }
}

# Rename Compute Adapters
# ------------------------------------------------------------
if ($ServerData.Network.Compute) {
    $Compute01 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq ($ServerData.Network.Compute[0] -replace("[:-]","-"))}
    if ($Compute01.ifIndex) {
        Rename-NetAdapter -Name $Compute01.Name -NewName "Compute01"

        if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Compute01.PnPDeviceID)").FriendlyName -ne "Compute Interface 1") {
            Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Compute01.PnPDeviceID)" -Name "FriendlyName" -Value "Compute Interface 1"
        }
    }

    $Compute02 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq ($ServerData.Network.Compute[1] -replace("[:-]","-"))}
    if ($Compute02.ifIndex) {
        Rename-NetAdapter -Name $Compute02.Name -NewName "Compute02"

        if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Compute02.PnPDeviceID)").FriendlyName -ne "Compute Interface 2") {
            Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Compute02.PnPDeviceID)" -Name "FriendlyName" -Value "Compute Interface 2"
        }
    }
}


# Rename Storage Adapters
# ------------------------------------------------------------
if ($ServerData.Network.Storage) {

    $Storage01 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq ($ServerData.Network.Storage[0].PhysicalAddress -replace("[:-]","-"))}
    if ($Storage01.ifIndex) {
        Rename-NetAdapter -Name $Storage01.Name -NewName "Storage01"

        if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Storage01.PnPDeviceID)").FriendlyName -ne "Storage Interface 1") {
            Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Storage01.PnPDeviceID)" -Name "FriendlyName" -Value "Storage Interface 1"
        }

        $Storage01Data = $ServerData.Network.Storage | Where {$_.PhysicalAddress -eq $Storage01.MacAddress}
        $Storage01Prefix = (($Storage01Data.SubnetMask -split '\.' | 
            ForEach-Object { [Convert]::ToString($_,2).PadLeft(8,'0') } ) -join("")) -replace '0','' |
                Measure-Object -Character |
                    Select-Object -ExpandProperty Characters


        if ($Storage01.Status -eq "Up") {
            New-NetIPAddress -InterfaceIndex $Storage01.ifIndex -IPAddress $Storage01Data.IPv4Address -PrefixLength $Storage01Prefix -AddressFamily IPv4
        } else {
            Add-Content -Path "$($env:SystemDrive)\Scripts\StorageIPConfig.ps1" `
                -Value "New-NetIPAddress -InterfaceIndex $($Storage01.ifIndex) -IPAddress $($Storage01Data.IPv4Address) -PrefixLength $Storage01Prefix -AddressFamily IPv4" 
        }
    }


    $Storage02 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq ($ServerData.Network.Storage[1].PhysicalAddress -replace("[:-]","-"))}
    if ($Storage02.ifIndex) {
        Rename-NetAdapter -Name $Storage02.Name -NewName "Storage02"

        if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Storage02.PnPDeviceID)").FriendlyName -ne "Storage Interface 2") {
            Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Storage02.PnPDeviceID)" -Name "FriendlyName" -Value "Storage Interface 2"
        }

        $Storage02Data = $ServerData.Network.Storage | Where {$_.PhysicalAddress -eq $Storage02.MacAddress}
        $Storage02Prefix = (($Storage02Data.SubnetMask -split '\.' | 
            ForEach-Object { [Convert]::ToString($_,2).PadLeft(8,'0') } ) -join("")) -replace '0','' |
                Measure-Object -Character |
                    Select-Object -ExpandProperty Characters

        if ($Storage02.Status -eq "Up") {
            New-NetIPAddress -InterfaceIndex $Storage02.ifIndex -IPAddress $Storage02Data.IPv4Address -PrefixLength $Storage02Prefix -AddressFamily IPv4
        } else {
            Add-Content -Path "$($env:SystemDrive)\Scripts\StorageIPConfig.ps1" `
                -Value "New-NetIPAddress -InterfaceIndex $($Storage02.ifIndex) -IPAddress $($Storage02Data.IPv4Address) -PrefixLength $Storage02Prefix -AddressFamily IPv4" `
        }
    }
}


# Wait for DSC to complete before using Hyper-V components
# ------------------------------------------------------------
$DscJob = Get-Job | Where-Object { $_.Command -like '*Start-DscConfiguration*' -and $_.State -eq 'Running' }
if ($DscJob) { $DscJob | Wait-Job | Receive-Job -ErrorAction Stop }


# Verify that the required Hyper-V feature is installed.
# ------------------------------------------------------------
$HyperVFeature = Get-WindowsFeature -Name Hyper-V
if ($HyperVFeature.InstallState -ne 'Installed') {
    throw "Hyper-V installation has not completed successfully."
}


# Load Module
# ------------------------------------------------------------
if (Get-Module -Name Hyper-V) {
    Import-Module Hyper-V -ErrorAction Stop
} else {
    throw "Hyper-V installation has not completed successfully."
}


if ( ($ServerData.Network.PhysicalAddress.Count -ge 1) -and (-NOT ($ServerData.Network.Compute)) ) {

    # ------------------------------------------------------------
    # Mgmt and Compute on SET Team
    # ------------------------------------------------------------

    # Create MGMT Team
    # ------------------------------------------------------------
    $Mgmt01 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq ($ServerData.Network.PhysicalAddress[0] -replace("[:-]","-"))}
    $MGMTSwitch = New-VMSwitch -Name "MgmtCompute" -AllowManagementOS $true -MinimumBandwidthMode Weight -EnableEmbeddedTeaming $true -NetAdapterName $Mgmt01.Name
    Get-VMNetworkAdapter -ManagementOS | Set-VMNetworkAdapter -DeviceNaming On

    # Add Adapter
    if ($Mgmt02.ifIndex) {
        $Mgmt02 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq ($ServerData.Network.PhysicalAddress[1] -replace("[:-]","-"))}
        Add-VMSwitchTeamMember -VMSwitch $MGMTSwitch -NetAdapterName $Mgmt02.name
    }


    # Set MGMT IP Address
    $MGMTAdapter = Get-NetAdapter | Where {$_.name -like "*$($MGMTSwitch.name)*"}
    New-NetIPAddress -InterfaceIndex $MGMTAdapter.ifIndex -IPAddress $ServerData.Network.IPv4Address -PrefixLength $IPPrefix -DefaultGateway $ServerData.Network.DefaultGateway -AddressFamily IPv4
    Set-DnsClientServerAddress -InterfaceIndex $MGMTAdapter.ifIndex -ServerAddresses $ServerData.Network.DNSServers


} elseif ( ($ServerData.Network.PhysicalAddress.Count -eq 1) -and ($ServerData.Network.Compute) ) {

    # ------------------------------------------------------------
    # Single MGMT Adapter
    # ------------------------------------------------------------
    New-NetIPAddress -InterfaceIndex $Mgmt01.ifIndex -IPAddress $ServerData.Network.IPv4Address -PrefixLength $IPPrefix -DefaultGateway $ServerData.Network.DefaultGateway -AddressFamily IPv4
    Set-DnsClientServerAddress -InterfaceIndex $Mgmt01.ifIndex -ServerAddresses $ServerData.Network.DNSServers


} elseif ( ($ServerData.Network.PhysicalAddress.Count -ge 1) -and ($ServerData.Network.Compute.count -ge 2) ) {

    # ------------------------------------------------------------
    # Mgmt on SET Team and Compute on SET Team
    # ------------------------------------------------------------

    # Create MGMT Team
    # ------------------------------------------------------------
    $Mgmt01 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq ($ServerData.Network.PhysicalAddress[0] -replace("[:-]","-"))}
    $MGMTSwitch = New-VMSwitch -Name "Management" -AllowManagementOS $true -MinimumBandwidthMode Weight -EnableEmbeddedTeaming $true -NetAdapterName $Mgmt01.Name
    Get-VMNetworkAdapter -Name $MGMTSwitch.name -ManagementOS | Set-VMNetworkAdapter -DeviceNaming On


    # Add Adapter
    if ($Mgmt02.ifIndex) {
        $Mgmt02 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq ($ServerData.Network.PhysicalAddress[1] -replace("[:-]","-"))}
        Add-VMSwitchTeamMember -VMSwitch $MGMTSwitch -NetAdapterName $Mgmt02.name
    }


    # Set MGMT IP Address
    Get-VMSwitch -Name $MGMTSwitch.name | fl
    $MGMTAdapter = Get-NetAdapter | Where {$_.name -like "vEthernet *$($MGMTSwitch.name)*"}
    New-NetIPAddress -InterfaceIndex $MGMTAdapter.ifIndex -IPAddress $ServerData.Network.IPv4Address -PrefixLength $IPPrefix -DefaultGateway $ServerData.Network.DefaultGateway -AddressFamily IPv4
    Set-DnsClientServerAddress -InterfaceIndex $MGMTAdapter.ifIndex -ServerAddresses $ServerData.Network.DNSServers



    # Create Compute Team
    # ------------------------------------------------------------
    $Compute01 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq ($ServerData.Network.Compute[0] -replace("[:-]","-"))}
    $MGMTSwitch = New-VMSwitch -Name "Compute" -AllowManagementOS $true -MinimumBandwidthMode Weight -EnableEmbeddedTeaming $true -NetAdapterName $Compute01.Name


    # Add Adapter
    if ($Compute02.ifIndex) {
        $Compute02 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq ($ServerData.Network.Compute[1] -replace("[:-]","-"))}
        Add-VMSwitchTeamMember -VMSwitch $MGMTSwitch -NetAdapterName $Compute02.name
    }
} else {

    throw "Unable to configure network, please verify configuration"

}



# Allow PING and Hyper-V replica.
# ------------------------------------------------------------
Get-NetFirewallRule | Where {$_.Name -like "*ICMP4*" -AND $_.Direction -eq "Inbound"} | Set-NetFirewallRule -Enabled True
Get-NetFirewallRule | Where {$_.Name -like "VIRT-HVRHTTP*" -AND $_.Direction -eq "Inbound"} | Set-NetFirewallRule -Enabled True


# Setup Time Sync.
# ------------------------------------------------------------
w32tm /config /manualpeerlist:"europe.pool.ntp.org" /syncfromflags:manual /update


# Disable automatic workstation locking
# ------------------------------------------------------------
Set-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -Name InactivityTimeoutSecs -Value 0 -Type DWord


# Disable screen saver for current user
# ------------------------------------------------------------
Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name ScreenSaveActive -Value '0'
Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name ScreenSaverIsSecure -Value '0'

# Prevent display timeout on AC power
# ------------------------------------------------------------
powercfg.exe /change monitor-timeout-ac 0


# Get  Current IP Address
# ------------------------------------------------------------
$Interface = Get-NetAdapter | Where-Object {$_.Status -EQ "UP"}
$CurrentIP = Get-NetIPAddress -AddressFamily IPv4 -InterfaceIndex $Interface.ifIndex


# Change Administrator password and show on screen.
# ------------------------------------------------------------
if (!((gwmi win32_computersystem).partofdomain)) {
    $NewPassword = $(-join ((48..57) + (65..90) + (97..122) | Get-Random -Count 15 | ForEach-Object {[char]$_}))
    $SecurePassword = ConvertTo-SecureString -string $NewPassword -AsPlainText -Force
    Set-LocalUser -Name Administrator -Password $SecurePassword

    $PwdCmd = @()
    $PwdCmd += "Write-Host `"=== IMPORTANT: Temporary local admin password ===`"`r`n" 
    $PwdCmd += "write-host `"`"`r`n" 
    $PwdCmd += "write-host `"Username : Administrator`r`n"
    $PwdCmd += "write-host `"Password : $NewPassword`r`n"
    $PwdCmd += "write-host `"`"`r`n" 
    $PwdCmd += "Write-Host `"Please ensure you are using the same password on all AZ Nodes`"`r`n" 
    $PwdCmd += "Write-Host `"RDP access is avalible on $($CurrentIP.IPAddress)`"`r`n" 
    $PwdCmd += "write-host `"`"`r`n" 
    $PwdCmd += "Read-Host -Prompt 'Press ENTER to close this window'`r`n" 
    $PwdCmd += "& 'C:\Scripts\CleanHPVNode.ps1'"
    $PwdCmd += "exit`r`n"

    Start-Process -FilePath 'powershell.exe' -ArgumentList "-Command $PwdCmd"

}
