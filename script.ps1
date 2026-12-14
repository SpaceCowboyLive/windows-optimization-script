<#
.SYNOPSIS
    SMB System Deployment & De-bloat Template Script
.DESCRIPTION
    Automates Windows optimization, debloating, service disabling, and application installation 
    for standardized SMB customer deployments.
.NOTES
    - Must be run as Administrator.
    - Review all sections before execution, especially the commented-out DiskPart section.
    - Target OS: Windows 10 / 11
#>

# =================================================================================================
# 0. ADMIN CHECK & SETUP
# =================================================================================================
if (!([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Restarting script with Administrator privileges..." -ForegroundColor Yellow
    Start-Process powershell.exe "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit
}

Write-Host "========================================================================" -ForegroundColor Cyan
Write-Host "  SMB SYSTEM DEPLOYMENT & DE-BLOAT TEMPLATE" -ForegroundColor Cyan
Write-Host "========================================================================" -ForegroundColor Cyan

# =================================================================================================
# 1. MANUAL CHECKLIST (Output for Technician)
# =================================================================================================
Write-Host "`n[!] MANUAL CHECKLIST - PLEASE VERIFY BEFORE PROCEEDING:" -ForegroundColor Yellow
Write-Host "  [ ] BIOS updated to latest version (backup BIOS preserved until confirmed)." -ForegroundColor White
Write-Host "  [ ] XMP/EXPO memory profile enabled in BIOS." -ForegroundColor White
Write-Host "  [ ] 'Re-Size BAR Support' and 'Above 4G Decoding' enabled in BIOS." -ForegroundColor White
Write-Host "  [ ] CSM (Compatibility Support Module) disabled in BIOS Boot menu." -ForegroundColor White
Write-Host "  [ ] GPU installed in the upper PCIe 16x slot with individual power cables." -ForegroundColor White
Write-Host "  [ ] GPU drivers updated using DDU and manufacturer website." -ForegroundColor White
Write-Host "  [ ] Smart Access Memory (AMD) or Re-BAR (NVIDIA) enabled in respective software." -ForegroundColor White
Write-Host "  [ ] Display Refresh Rate set to maximum in Advanced Display Settings." -ForegroundColor White
Write-Host "  [ ] HDR and 'Use HDR' toggled ON in System > Display (if monitor supports it)." -ForegroundColor White
Write-Host "  [ ] O&O ShutUp10++ reviewed and 'Apply all recommended settings' executed." -ForegroundColor White
Write-Host "========================================================================`n" -ForegroundColor Cyan

$continue = Read-Host "Have you completed/verified the manual steps above? (Y/N)"
if ($continue -ne 'Y' -and $continue -ne 'y') {
    Write-Host "Script aborted. Please complete manual steps first." -ForegroundColor Red
    exit
}

# =================================================================================================
# 2. DISK CONVERSION (COMMENTED OUT - DANGER: DATA LOSS)
# =================================================================================================
<#
Write-Host "`n[!] WARNING: GPT CONVERSION SECTION" -ForegroundColor Red
Write-Host "This section is commented out by default. Uncommenting and running WILL ERASE ALL DATA on the selected disk." -ForegroundColor Red
# $diskNum = Read-Host "Enter disk number to convert to GPT (e.g., 0)"
# $diskpartScript = @"
# select disk $diskNum
# clean
# convert gpt
# exit
# "@
# $diskpartScript | Out-File -FilePath "$env:TEMP\convert_gpt.txt" -Encoding ascii
# diskpart /s "$env:TEMP\convert_gpt.txt"
# Remove-Item "$env:TEMP\convert_gpt.txt"
#>

# =================================================================================================
# 3. WINDOWS DEBLOAT & AI REMOVAL
# =================================================================================================
Write-Host "`n[+] Running Raphire Win11 Debloat Script..." -ForegroundColor Green
try {
    & ([scriptblock]::Create((irm "https://debloat.raphi.re/")))
} catch {
    Write-Host "  [-] Raphire Debloat failed or was interrupted." -ForegroundColor Red
}

Write-Host "`n[+] Running Remove Windows AI Script..." -ForegroundColor Green
try {
    & ([scriptblock]::Create((irm "https://raw.githubusercontent.com/zoicware/RemoveWindowsAI/main/RemoveWindowsAi.ps1"))) -nonInteractive -backupMode -AllOptions
} catch {
    Write-Host "  [-] Remove Windows AI script failed or was interrupted." -ForegroundColor Red
}

# =================================================================================================
# 4. REGISTRY OPTIMIZATIONS
# =================================================================================================
Write-Host "`n[+] Applying Registry Optimizations..." -ForegroundColor Green

# Enable Game Mode
New-Item -Path "HKCU:\Software\Microsoft\GameBar" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Microsoft\GameBar" -Name "AutoGameModeEnabled" -Value 1 -Type DWORD -Force

# Hardware-Accelerated GPU Scheduling
New-Item -Path "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" -Force | Out-Null
Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" -Name "HwSchMode" -Value 2 -Type DWORD -Force

# Disable Enhance Pointer Precision (Mouse)
Set-ItemProperty -Path "HKCU:\Control Panel\Mouse" -Name "MouseSpeed" -Value "0" -Force
Set-ItemProperty -Path "HKCU:\Control Panel\Mouse" -Name "MouseThreshold1" -Value "0" -Force
Set-ItemProperty -Path "HKCU:\Control Panel\Mouse" -Name "MouseThreshold2" -Value "0" -Force

# Disable Memory Integrity (Core Isolation)
reg.exe add "HKEY_LOCAL_MACHINE\SYSTEM\ControlSet001\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity" /t "REG_DWORD" /v "Enabled" /d "00000000" /f | Out-Null

# Enable Legacy Right-Click Menu (Windows 11)
reg.exe add "HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32" /f /ve | Out-Null

# File Explorer Optimizations
$explorerPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
Set-ItemProperty -Path $explorerPath -Name "UseCompactMode" -Value 1 -Force
Set-ItemProperty -Path $explorerPath -Name "Hidden" -Value 1 -Force
Set-ItemProperty -Path $explorerPath -Name "ShowFullPath" -Value 1 -Force
Set-ItemProperty -Path $explorerPath -Name "HideFileExt" -Value 0 -Force
Set-ItemProperty -Path $explorerPath -Name "ShowSyncProviderNotifications" -Value 0 -Force

# Desktop Icon Settings (This PC, Control Panel, User Files)
$desktopIcons = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel"
New-Item -Path $desktopIcons -Force | Out-Null
Set-ItemProperty -Path $desktopIcons -Name "{20D04FE0-3AEA-1069-A2D8-08002B30309D}" -Value 0 -Force # This PC
Set-ItemProperty -Path $desktopIcons -Name "{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}" -Value 0 -Force # Control Panel
Set-ItemProperty -Path $desktopIcons -Name "{59031a47-3f72-44a7-89c5-5595fe6b30ee}" -Value 0 -Force # User Files

# Disable Sticky Keys interference
Set-ItemProperty -Path "HKCU:\Control Panel\Accessibility\StickyKeys" -Name "Flags" -Value "506" -Force

# Enable Storage Sense
New-Item -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy" -Name "01" -Value 1 -Type DWORD -Force

# Disable Notifications & Actions
New-Item -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications" -Name "ToastEnabled" -Value 0 -Type DWORD -Force

Write-Host "  [+] Registry optimizations applied." -ForegroundColor Green

# =================================================================================================
# 5. SERVICES & FEATURES
# =================================================================================================
Write-Host "`n[+] Disabling Unnecessary Services & Features..." -ForegroundColor Green

# Disable Telemetry and Tracking Services
Set-Service -Name DiagTrack -StartupType Disabled
Stop-Service -Name DiagTrack -Force -ErrorAction SilentlyContinue
Set-Service -Name TrkWks -StartupType Disabled
Stop-Service -Name TrkWks -Force -ErrorAction SilentlyContinue

# Disable Virtual Machine Platform
Disable-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform -NoRestart -ErrorAction SilentlyContinue

# =================================================================================================
# 6. O&O ShutUp10++ INSTALLATION & CONFIGURATION
# =================================================================================================
Write-Host "`n[+] Downloading and preparing O&O ShutUp10++..." -ForegroundColor Green
$ooDir = "C:\Tools\OOSU10"
if (!(Test-Path $ooDir)) {
    New-Item -ItemType Directory -Force -Path $ooDir | Out-Null
}
$ooExe = "$ooDir\OOSU10.exe"

try {
    Invoke-WebRequest -Uri "https://dl5.oo-software.com/files/ooshutup10/OOSU10.exe" -OutFile $ooExe -UseBasicParsing
    Write-Host "  [+] O&O ShutUp10 downloaded successfully to $ooExe" -ForegroundColor Green
    
    Write-Host "  [i] Launching O&O ShutUp10++ for technician review..." -ForegroundColor Yellow
    Write-Host "  [i] PLEASE CLICK 'Apply all recommended settings' (green buttons) in the GUI, then close the app to continue." -ForegroundColor Cyan
    Start-Process -FilePath $ooExe -Wait
    Write-Host "  [+] O&O ShutUp10++ configuration completed." -ForegroundColor Green
} catch {
    Write-Host "  [-] Failed to download O&O ShutUp10. Please download manually from https://www.oo-software.com/en/shutup10" -ForegroundColor Red
}

# =================================================================================================
# 7. SYSTEM MAINTENANCE & HEALTH
# =================================================================================================
Write-Host "`n[+] Running System Maintenance (Disk Cleanup, Optimize, SFC, DISM)..." -ForegroundColor Green

# Disk Cleanup (Auto-clean)
Start-Process cleanmgr -ArgumentList "/autoclean" -Wait -WindowStyle Hidden

# Optimize Drives (ReTrim for SSDs)
Optimize-Volume -DriveLetter C -ReTrim -Verbose -ErrorAction SilentlyContinue

# System Health Checks
Write-Host "  -> Running SFC /scannow..." -ForegroundColor Gray
sfc.exe /scannow | Out-Host

Write-Host "  -> Running DISM RestoreHealth..." -ForegroundColor Gray
dism.exe /Online /Cleanup-Image /RestoreHealth | Out-Host

Write-Host "  -> Running DISM StartComponentCleanup /ResetBase..." -ForegroundColor Gray
dism.exe /Online /Cleanup-Image /StartComponentCleanup /ResetBase | Out-Host

# =================================================================================================
# 8. POWER PLAN
# =================================================================================================
Write-Host "`n[+] Setting Power Plan to High Performance..." -ForegroundColor Green
powercfg -setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c

# =================================================================================================
# 9. APPLICATION INSTALLATION (CHOCOLATEY)
# =================================================================================================
Write-Host "`n[+] Installing Chocolatey Package Manager..." -ForegroundColor Green
Set-ExecutionPolicy Bypass -Scope Process -Force
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
iex ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))

Write-Host "`n[+] Installing Standard SMB Applications via Chocolatey..." -ForegroundColor Green
$apps = @(
    "chocolateygui",
    "hwinfo",
    "wintree",
    "voicemeeter",       # Voicemeeter Banana
    "winaero-tweaker",
    "7zip",
    "notepadplusplus",
    "ccleaner",
    "keepassxc",
    "rufus"
)

foreach ($app in $apps) {
    Write-Host "  -> Installing $app..." -ForegroundColor Gray
    choco install $app -y --no-progress
}

Write-Host "`n[!] REMINDER: Manually download and install the following if needed:" -ForegroundColor Yellow
Write-Host "  - NVIDIA/AMD GPU Drivers (if not already done via DDU)" -ForegroundColor White
Write-Host "  - Intel WiFi/BT Drivers (if applicable)" -ForegroundColor White

# Ninite Updater (Pre-configured URL from prompt)
Write-Host "`n[+] Launching Ninite Updater (if configured)..." -ForegroundColor Green
Start-Process "https://ninite.com/updater/e11ef3d747f26f4737433e14021bfaa8703ee051/"

# =================================================================================================
# 10. COMPLETION & REBOOT
# =================================================================================================
Write-Host "`n========================================================================" -ForegroundColor Cyan
Write-Host "  DEPLOYMENT SCRIPT COMPLETED SUCCESSFULLY" -ForegroundColor Cyan
Write-Host "========================================================================" -ForegroundColor Cyan
Write-Host "A system reboot is required to apply all changes (especially DISM, Registry, and Features)." -ForegroundColor Yellow

$reboot = Read-Host "Do you want to reboot the system now? (Y/N)"
if ($reboot -eq 'Y' -or $reboot -eq 'y') {
    Write-Host "Rebooting system in 5 seconds..." -ForegroundColor Red
    Start-Sleep -Seconds 5
    Restart-Computer -Force
} else {
    Write-Host "Please remember to manually reboot the system before delivering to the customer." -ForegroundColor Yellow
}
