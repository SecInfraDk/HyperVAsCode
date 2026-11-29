<#

    Cleanup after Prep Node

#>


# Remove Autologin
# ------------------------------------------------------------
$Winlogon = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
Remove-ItemProperty $Winlogon -Name AutoAdminLogon, DefaultPassword, DefaultUserName, DefaultDomainName -ErrorAction SilentlyContinue


# Reset Inactivity Timeout
# ------------------------------------------------------------
Remove-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" -Name InactivityTimeoutSecs -ErrorAction SilentlyContinue


# Reset Screen saver
# ------------------------------------------------------------
Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name ScreenSaveActive -Value "1"
Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name ScreenSaverIsSecure -Value "1"


# Cleanup Unattend.
# ------------------------------------------------------------
Get-ChildItem "$($env:SystemRoot)\Panther" -Recurse -File -Include "*unattend*.xml" | Remove-Item -Force

