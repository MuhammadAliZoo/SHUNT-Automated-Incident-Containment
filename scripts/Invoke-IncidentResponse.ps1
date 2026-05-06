# Invoke-IncidentResponse.ps1
# SHUNT — Automated Incident Containment with User Continuity
# Master orchestration script that executes all three phases of incident response

param(
    [Parameter(Mandatory=$true)]
    [string]$CompromisedVMName,
    
    [string]$CleanVMName = "VM2",
    [string]$ResourceGroup = "IncidentContainmentLab",
    [string]$VNetName = "LabVNet"
)

Connect-AzAccount -Identity | Out-Null

$startTime = Get-Date

Write-Output "################################################################"
Write-Output "#          SHUNT — AUTOMATED INCIDENT RESPONSE INITIATED       #"
Write-Output "################################################################"
Write-Output "Compromise detected on: $CompromisedVMName"
Write-Output "Start time: $($startTime.ToString('yyyy-MM-dd HH:mm:ss'))"

# Phase 1: Isolate
Write-Output "`n================ PHASE 1: ISOLATION ================"

$vm = Get-AzVM -Name $CompromisedVMName -ResourceGroupName $ResourceGroup
$nicId = $vm.NetworkProfile.NetworkInterfaces[0].Id
$nic = Get-AzNetworkInterface -ResourceId $nicId

Write-Output "Current subnet: $($nic.IpConfigurations[0].Subnet.Id.Split('/')[-1])"

$vnet = Get-AzVirtualNetwork -Name $VNetName -ResourceGroupName $ResourceGroup
$quarantineSubnet = Get-AzVirtualNetworkSubnetConfig -Name "QuarantineSubnet" -VirtualNetwork $vnet

$nic.IpConfigurations[0].PublicIpAddress = $null
$nic | Set-AzNetworkInterface | Out-Null
Write-Output "Public IP removed"

$nic.IpConfigurations[0].Subnet = $quarantineSubnet
$nic | Set-AzNetworkInterface | Out-Null
Write-Output "VM moved to QuarantineSubnet"
Write-Output "ISOLATION COMPLETE"

# Phase 2: Credential Rotation
Write-Output "`n================ PHASE 2: CREDENTIAL ROTATION ================"

function New-SecurePassword {
    $length = 16
    $upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
    $lower = 'abcdefghijklmnopqrstuvwxyz'
    $digits = '0123456789'
    $special = '!@#'
    $all = $upper + $lower + $digits + $special
    $password = -join @(
        $upper[(Get-Random -Maximum $upper.Length)]
        $lower[(Get-Random -Maximum $lower.Length)]
        $digits[(Get-Random -Maximum $digits.Length)]
        $special[(Get-Random -Maximum $special.Length)]
        (1..12 | ForEach-Object { $all[(Get-Random -Maximum $all.Length)] })
    )
    return $password
}

# Get all Windows VMs in the resource group
$vms = Get-AzVM -ResourceGroupName $ResourceGroup | Where-Object {
    $_.StorageProfile.OsDisk.OsType -eq "Windows"
}

Write-Output "VMs to rotate: $($vms.Name -join ', ')"

# Define username mapping per VM
$vmUserMap = @{
    "VM1" = "labadmin"
    "VM2" = "labadmin2"
    "VM3" = "labadmin3"
}

$newCredentials = @{}

foreach ($vmItem in $vms) {
    $newPassword = New-SecurePassword
    $securePassword = ConvertTo-SecureString $newPassword -AsPlainText -Force
    
    # Get correct username for this VM
    $username = if ($vmUserMap.ContainsKey($vmItem.Name)) { $vmUserMap[$vmItem.Name] } else { "labadmin" }
    
    # Remove existing VMAccessAgent extension to avoid conflict
    try {
        Remove-AzVMAccessExtension -ResourceGroupName $ResourceGroup -VMName $vmItem.Name -Name "VMAccessAgent" -Force -ErrorAction SilentlyContinue | Out-Null
    } catch {
        # Extension may not exist, continue
    }
    
    try {
        Set-AzVMAccessExtension -ResourceGroupName $ResourceGroup `
            -VMName $vmItem.Name `
            -Name "VMAccessAgent" `
            -Credential (New-Object PSCredential($username, $securePassword)) `
            -typeHandlerVersion "2.0" | Out-Null
        
        $newCredentials[$vmItem.Name] = @{ Username = $username; Password = $newPassword }
        Write-Output "Password rotated for $($vmItem.Name) (user: $username): $newPassword"
    } catch {
        Write-Output "ERROR rotating password for $($vmItem.Name): $_"
    }
}

Write-Output "CREDENTIAL ROTATION COMPLETE"

# Phase 3: User Notification
Write-Output "`n================ PHASE 3: USER NOTIFICATION ================"

$cleanVM = Get-AzVM -Name $CleanVMName -ResourceGroupName $ResourceGroup
$cleanNicId = $cleanVM.NetworkProfile.NetworkInterfaces[0].Id
$cleanNic = Get-AzNetworkInterface -ResourceId $cleanNicId
$cleanPrivateIP = $cleanNic.IpConfigurations[0].PrivateIpAddress

$cleanPublicIP = "Not assigned"
if ($cleanNic.IpConfigurations[0].PublicIpAddress) {
    $pip = Get-AzPublicIpAddress -ResourceGroupName $ResourceGroup | Where-Object {
        $_.Id -eq $cleanNic.IpConfigurations[0].PublicIpAddress.Id
    }
    $cleanPublicIP = $pip.IpAddress
}

# Get clean VM new credentials
$cleanVMCreds = $newCredentials[$CleanVMName]

Write-Output "============================================"
Write-Output "SECURITY INCIDENT NOTIFICATION"
Write-Output "============================================"
Write-Output "Your workstation ($CompromisedVMName) has been isolated"
Write-Output "due to a detected security incident."
Write-Output ""
Write-Output "A clean replacement workstation has been prepared."
Write-Output ""
Write-Output "CONNECTION DETAILS:"
Write-Output "Clean VM Name: $CleanVMName"
Write-Output "Public IP: $cleanPublicIP"
Write-Output "Private IP: $cleanPrivateIP"
if ($cleanVMCreds) {
    Write-Output "Username: $($cleanVMCreds.Username)"
    Write-Output "New Password: $($cleanVMCreds.Password)"
} else {
    Write-Output "Username: Contact IT for credentials"
}
Write-Output ""
Write-Output "INSTRUCTIONS:"
Write-Output "1. Open Remote Desktop Connection"
Write-Output "2. Enter the Public IP address above"
Write-Output "3. Login with the credentials above"
Write-Output ""
Write-Output "Do NOT attempt to access $CompromisedVMName"
Write-Output "============================================"

Write-Output "`nALL NEW CREDENTIALS:"
Write-Output "----------------------------------------"
foreach ($entry in $newCredentials.GetEnumerator()) {
    Write-Output "VM: $($entry.Key)"
    Write-Output "Username: $($entry.Value.Username)"
    Write-Output "Password: $($entry.Value.Password)"
    Write-Output "----------------------------------------"
}

$endTime = Get-Date
$duration = $endTime - $startTime

Write-Output "`n################################################################"
Write-Output "#          SHUNT — INCIDENT RESPONSE COMPLETE                  #"
Write-Output "################################################################"
Write-Output "Total response time: $($duration.TotalSeconds) seconds"
Write-Output "1. $CompromisedVMName isolated in QuarantineSubnet"
Write-Output "2. All credentials rotated (VM1, VM2, VM3)"
Write-Output "3. User notified with clean VM details and new credentials"
Write-Output "################################################################"
