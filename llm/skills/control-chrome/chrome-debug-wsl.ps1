#Requires -RunAsAdministrator
<#
Lets WSL (NAT networking) reach Chrome's DevTools port, which Chrome binds to 127.0.0.1 only.

Forwards <WSL adapter address>:<Port> to 127.0.0.1:<Port> with netsh portproxy, and allows it
through the firewall for the WSL subnet only. The WSL adapter address changes after a reboot,
so re-run this after each reboot. Run with -Remove to take the forward and the firewall rule away.

Usage (elevated PowerShell):
  powershell -ExecutionPolicy Bypass -File chrome-debug-wsl.ps1
  powershell -ExecutionPolicy Bypass -File chrome-debug-wsl.ps1 -Remove
#>
param([int]$Port = 9222, [switch]$Remove)

$ErrorActionPreference = 'Stop'
$ruleName = "Chrome DevTools from WSL ($Port)"

# Remove forwards on this port left by earlier runs, whose listen address may be stale.
netsh interface portproxy show v4tov4 | Select-String "^\s*(\S+)\s+$Port\s" | ForEach-Object {
    $old = $_.Matches[0].Groups[1].Value
    netsh interface portproxy delete v4tov4 listenaddress=$old listenport=$Port | Out-Null
}
Remove-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue

if ($Remove) {
    Write-Host "Removed the port $Port forward and firewall rule."
    return
}

$adapter = Get-NetIPAddress -AddressFamily IPv4 | Where-Object InterfaceAlias -like 'vEthernet (WSL*' | Select-Object -First 1
if (-not $adapter) { throw "No WSL virtual adapter found. Start WSL, then run this again." }
$wslIp = $adapter.IPAddress

# portproxy depends on the IP Helper service.
Start-Service iphlpsvc

# Listen only on the WSL-facing address, never 0.0.0.0: the DevTools port gives full control of the browser.
netsh interface portproxy add v4tov4 listenaddress=$wslIp listenport=$Port connectaddress=127.0.0.1 connectport=$Port | Out-Null

New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Protocol TCP `
    -InterfaceAlias $adapter.InterfaceAlias -LocalAddress $wslIp -LocalPort $Port `
    -RemoteAddress LocalSubnet -Action Allow | Out-Null

Write-Host "Forwarding ${wslIp}:$Port -> 127.0.0.1:$Port. From WSL: curl http://${wslIp}:$Port/json/version"
