<#

    Auto Configure Hyper-V Fabric Node

#>


# Cleanup System drive
# ------------------------------------------------------------
if (Test-Path -Path "$($ENV:SystemDrive)\Windows.old") {
    Remove-Item -Path "$($ENV:SystemDrive)\Windows.old" -Recurse -Force
}


# Rename Network Adapters and Configure IP address.
# ------------------------------------------------------------
$ServerNode = Get-Content -Path "$($env:SystemDrive)\Scripts\Node.json" | ConvertFrom-Json
$Interfaces = $ServerNode.Interfaces -replace("[:-]","-")


# Verify NO interface have the Management IP Address
# ------------------------------------------------------------
Get-NetIPAddress -AddressFamily IPv4 | ForEach-Object {
    if ($_.IPAddress -eq $ServerNode.IPAddress) {
        Remove-NetIPAddress -InterfaceIndex $_.InterfaceIndex -Confirm:$false
    }
}


# Calculate IP Prefix
# ------------------------------------------------------------
$IPPrefix = (($($ServerNode.Subnet) -split '\.' | 
    ForEach-Object { [Convert]::ToString($_,2).PadLeft(8,'0') } ) -join("")) -replace '0','' |
        Measure-Object -Character |
            Select-Object -ExpandProperty Characters


if ($Interfaces.Count -eq 4) {

    # Rename MGMT-Compute Adapters
    # ------------------------------------------------------------
    $Mgmt01 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq $Interfaces[0]}
    Rename-NetAdapter -Name $Mgmt01.Name -NewName "MgmtCompute01"

    if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Mgmt01.PnPDeviceID)").FriendlyName -ne "MGMT Uplink Interface 1") {
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Mgmt01.PnPDeviceID)" -Name "FriendlyName" -Value "MGMT Uplink Interface 1"
    }


    $Mgmt02 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq $Interfaces[1]}
    Rename-NetAdapter -Name $Mgmt02.Name -NewName "MgmtCompute02"

    if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Mgmt02.PnPDeviceID)").FriendlyName -ne "MGMT Uplink Interface 2") {
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Mgmt02.PnPDeviceID)" -Name "FriendlyName" -Value "MGMT Uplink Interface 2"
    }

    # Rename Storage Adapters
    # ------------------------------------------------------------
    $Storage01 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq $Interfaces[2]}
    Rename-NetAdapter -Name $Storage01.Name -NewName "Storage01"

    if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Storage01.PnPDeviceID)").FriendlyName -ne "Storage Interface 1") {
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Storage01.PnPDeviceID)" -Name "FriendlyName" -Value "Storage Interface 1"
    }


    $Storage02 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq $Interfaces[3]}
    Rename-NetAdapter -Name $Storage02.Name -NewName "Storage02"

    if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Storage02.PnPDeviceID)").FriendlyName -ne "Storage Interface 2") {
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Storage02.PnPDeviceID)" -Name "FriendlyName" -Value "Storage Interface 2"
    }


} elseif ($Interfaces.Count -eq 6) {

    # Rename Mgmt Adapters
    # ------------------------------------------------------------
    $Mgmt01 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq $Interfaces[0]}
    Rename-NetAdapter -Name $Mgmt01.Name -NewName "Mgmt01"

    if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Mgmt01.PnPDeviceID)").FriendlyName -ne "MGMT Uplink Interface 1") {
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Mgmt01.PnPDeviceID)" -Name "FriendlyName" -Value "MGMT Uplink Interface 1"
    }


    $Mgmt02 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq $Interfaces[1]}
    Rename-NetAdapter -Name $Mgmt02.Name -NewName "Mgmt02"

    if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Mgmt02.PnPDeviceID)").FriendlyName -ne "MGMT Uplink Interface 2") {
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Mgmt02.PnPDeviceID)" -Name "FriendlyName" -Value "MGMT Uplink Interface 2"
    }


    # Rename Compute Adapters
    # ------------------------------------------------------------
    $Compute01 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq $Interfaces[2]}
    Rename-NetAdapter -Name $Compute01.Name -NewName "Compute01"

    if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Compute01.PnPDeviceID)").FriendlyName -ne "Compute Interface 1") {
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Compute01.PnPDeviceID)" -Name "FriendlyName" -Value "Compute Interface 1"
    }

    $Compute02 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq $Interfaces[3]}
    Rename-NetAdapter -Name $Compute02.Name -NewName "Compute02"

    if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Compute02.PnPDeviceID)").FriendlyName -ne "Compute Interface 2") {
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Compute02.PnPDeviceID)" -Name "FriendlyName" -Value "Compute Interface 2"
    }


    # Rename Storage Adapters
    # ------------------------------------------------------------
    $Storage01 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq $Interfaces[4]}
    Rename-NetAdapter -Name $Storage01.Name -NewName "Storage01"

    if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Storage01.PnPDeviceID)").FriendlyName -ne "Storage Interface 1") {
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Storage01.PnPDeviceID)" -Name "FriendlyName" -Value "Storage Interface 1"
    }

    $Storage02 = Get-NetAdapter -Physical | Where {$_.MacAddress -eq $Interfaces[5]}
    Rename-NetAdapter -Name $Storage02.Name -NewName "Storage02"

    if ((Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Storage02.PnPDeviceID)").FriendlyName -ne "Storage Interface 2") {
        Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Storage02.PnPDeviceID)" -Name "FriendlyName" -Value "Storage Interface 2"
    }


} else {

    Write-Warning "Unexpected number of interfaces ($($Interfaces.Count)) detected."

}

if ($Interfaces.Count -ge 2) {

    # Create MGMT Team
    # ------------------------------------------------------------
    $MGMTSwitch = New-VMSwitch -Name "Default Switch" -AllowManagementOS $true -MinimumBandwidthMode Weight -EnableEmbeddedTeaming $true -NetAdapterName (Get-NetAdapter -Physical | Where {$_.MacAddress -eq $Interfaces[1]}).name
    Get-VMNetworkAdapter -ManagementOS | Set-VMNetworkAdapter -DeviceNaming On
    Add-VMSwitchTeamMember -VMSwitch $MGMTSwitch -NetAdapterName (Get-NetAdapter -Physical | Where {$_.MacAddress -eq $Interfaces[0]}).name
    #Get-VMSwitchTeam -Name "Default Switch" | fl
    #Get-VMSwitch -Name "Default Switch" | Remove-VMSwitch


    # Set MGMT IP Address
    $MGMTAdapter = Get-NetAdapter | Where {$_.name -like "*$($MGMTSwitch.name)*"}
    New-NetIPAddress -InterfaceIndex $MGMTAdapter.ifIndex -IPAddress $ServerNode.IPAddress -PrefixLength $IPPrefix -DefaultGateway $ServerNode.Gateway -AddressFamily IPv4
    Set-DnsClientServerAddress -InterfaceIndex $MGMTAdapter.ifIndex -ServerAddresses $ServerNode.DNSServers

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
