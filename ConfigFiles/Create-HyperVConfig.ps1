<#

    Create HPV Connection JSON configuration file.

#>

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# Query window
# ------------------------------------------------------------
$Queryform = New-Object System.Windows.Forms.Form
$Queryform.Text = 'Create Hyper-V Secrets file'
$Queryform.Size = New-Object System.Drawing.Size(500,230)
$Queryform.StartPosition = 'CenterScreen'
$Queryform.FormBorderStyle = 'Fixed3D'
$Queryform.MaximizeBox = $false
$Queryform.MinimizeBox = $false


# DisplayName Label
$DisplayNameLabel = New-Object System.Windows.Forms.Label
$DisplayNameLabel.Location = New-Object System.Drawing.Point(10,10)
$DisplayNameLabel.Size = New-Object System.Drawing.Size(80,20)
$DisplayNameLabel.Text = 'Display Name:'
$Queryform.Controls.Add($DisplayNameLabel)

# DisplayName
$DisplayName = New-Object System.Windows.Forms.TextBox
$DisplayName.Location = New-Object System.Drawing.Point(100,10)
$DisplayName.Size = New-Object System.Drawing.Size(300,20)
$DisplayName.Text = "Hyper-V Standalone Node"
$Queryform.Controls.Add($DisplayName)


# HostName Label
$HostNameLabel = New-Object System.Windows.Forms.Label
$HostNameLabel.Location = New-Object System.Drawing.Point(10,35)
$HostNameLabel.Size = New-Object System.Drawing.Size(80,20)
$HostNameLabel.Text = 'Host Name:'
$Queryform.Controls.Add($HostNameLabel)

# HostName
$HostName = New-Object System.Windows.Forms.TextBox
$HostName.Location = New-Object System.Drawing.Point(100,35)
$HostName.Size = New-Object System.Drawing.Size(170,20)
$HostName.Text = "FA-Node-01"
$Queryform.Controls.Add($HostName)


# Host Label
$HostLabel = New-Object System.Windows.Forms.Label
$HostLabel.Location = New-Object System.Drawing.Point(10,60)
$HostLabel.Size = New-Object System.Drawing.Size(80,20)
$HostLabel.Text = 'IP Address:'
$Queryform.Controls.Add($HostLabel)

# Host Address
$IPAddress = New-Object System.Windows.Forms.TextBox
$IPAddress.Location = New-Object System.Drawing.Point(100,60)
$IPAddress.Size = New-Object System.Drawing.Size(170,20)
$IPAddress.Text = ""
$Queryform.Controls.Add($IPAddress)


# UserName Label
$UserNameLabel = New-Object System.Windows.Forms.Label
$UserNameLabel.Location = New-Object System.Drawing.Point(10,85)
$UserNameLabel.Size = New-Object System.Drawing.Size(80,20)
$UserNameLabel.Text = 'User Name:'
$Queryform.Controls.Add($UserNameLabel)

# UserName
$UserName = New-Object System.Windows.Forms.TextBox
$UserName.Location = New-Object System.Drawing.Point(100,85)
$UserName.Size = New-Object System.Drawing.Size(170,20)
$UserName.Text = "HPV-Admin"
$Queryform.Controls.Add($UserName)

# Domain Label
$DomainLabel = New-Object System.Windows.Forms.Label
$DomainLabel.Location = New-Object System.Drawing.Point(10,110)
$DomainLabel.Size = New-Object System.Drawing.Size(80,20)
$DomainLabel.Text = 'Domin Name:'
$Queryform.Controls.Add($DomainLabel)

# Domain
$DomainName = New-Object System.Windows.Forms.TextBox
$DomainName.Location = New-Object System.Drawing.Point(100,110)
$DomainName.Size = New-Object System.Drawing.Size(170,20)
$DomainName.Text = ""
$Queryform.Controls.Add($DomainName)


# Password Label
$PasswordLabel = New-Object System.Windows.Forms.Label
$PasswordLabel.Location = New-Object System.Drawing.Point(10,135)
$PasswordLabel.Size = New-Object System.Drawing.Size(80,20)
$PasswordLabel.Text = 'Password:'
$Queryform.Controls.Add($PasswordLabel)

# Password
$Password = New-Object System.Windows.Forms.TextBox
$Password.Location = New-Object System.Drawing.Point(100,135)
$Password.Size = New-Object System.Drawing.Size(170,20)
$Password.Text = "1234567890123456789012345"
$Queryform.Controls.Add($Password)

# ------------------------------------------------------------
# Buttons
# ------------------------------------------------------------

# Add / Update button
$updateButton = New-Object System.Windows.Forms.Button
$updateButton.Location = New-Object System.Drawing.Point(330,165)
$updateButton.Size = New-Object System.Drawing.Size(73,22)
$updateButton.Text = 'Save'
$updateButton.Add_Click({

    # Create SaveAs Dialog
    $SaveDialog = New-Object System.Windows.Forms.SaveFileDialog
    $SaveDialog.Title  = "Save configuration file"
    $SaveDialog.Filter = "Config files (*.json)|*.json|All files (*.*)|*.*"
    $SaveDialog.FileName = "HyperV-Connection.json"
    $SaveDialog.InitialDirectory = $(Split-Path -Path $PSScriptRoot -Qualifier)

    $SaveDialog.ShowDialog()

    # Create JSON file.
    [pscustomobject]@{
        DisplayName = $DisplayName.Text
        HostName = $HostName.Text
        IPAddress = $IPAddress.Text
        UserName = $UserName.Text
        DomainName = $DomainName.Text
        Password = $Password.Text

    } | Convertto-Json | Out-File -FilePath $SaveDialog.FileName -Encoding utf8

    # Close form.
    $Queryform.Close()
})
$Queryform.Controls.Add($updateButton)

# Exit Button
$exitButton = New-Object System.Windows.Forms.Button
$exitButton.Location = New-Object System.Drawing.Point(405,165)
$exitButton.Size = New-Object System.Drawing.Size(73,22)
$exitButton.Text = 'Exit'
$Queryform.CancelButton = $exitButton
$Queryform.Controls.Add($exitButton)

$Queryform.ShowDialog() | Out-Null
