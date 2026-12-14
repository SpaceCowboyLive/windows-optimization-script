<#
.SYNOPSIS
    Universal System Deployment & De-bloat Template with Automated GPU Handoff
.DESCRIPTION
    Automates Windows optimization, debloating, privacy hardening, and application installation.
    Features zero-prompt GPU hardware detection (NVIDIA, AMD, Intel), automatic driver retrieval 
    via winget, and a post-reboot Scheduled Task handoff that cleans up after itself.
.NOTES
    - Must be run as Administrator.
    - Target OS: Windows 10 / 11
.PARAMETER SkipGPUSetup
    Internal parameter used by the post-reboot handoff to skip the GPU setup phase.
#>
param([switch]$SkipGPUSetup)

# =================================================================================================
# 0. ADMIN CHECK & SETUP
# =================================================================================================
if (!([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Restarting script with Administrator privileges..." -ForegroundColor Yellow
    Start-Process powershell.exe "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit
}

Write-Host "========================================================================" -ForegroundColor Cyan
Write-Host "  UNIVERSAL SYSTEM DEPLOYMENT & DE-BLOAT TEMPLATE" -ForegroundColor Cyan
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
Write-Host "  [ ] Smart Access Memory (AMD) or Re-BAR (NVIDIA/Intel) enabled in respective software." -ForegroundColor White
Write-Host "  [ ] Display Refresh Rate set to maximum in Advanced Display Settings." -ForegroundColor White
Write-Host "  [ ] HDR and 'Use HDR' toggled ON in System > Display (if monitor supports it)." -ForegroundColor White
Write-Host "========================================================================`n" -ForegroundColor Cyan

# =================================================================================================
# 1.5 GPU DRIVER AUTOMATION PREP (ZERO-PROMPT HANDOFF)
# =================================================================================================
$wosDir = "C:\Temp\WOS"

if (-not $SkipGPUSetup) {
    $gpuAuto = Read-Host "Do you want to automate GPU driver installation using DDU and a post-reboot handoff? (Y/N)"
    
    if ($gpuAuto -eq 'Y' -or $gpuAuto -eq 'y') {
        Write-Host "`n[+] Detecting GPU Hardware..." -ForegroundColor Green
        
        # 1. Detect all PCI GPUs via WMI (Handles iGPUs, APUs, and dGPUs)
        $gpus = Get-CimInstance Win32_VideoController | Where-Object { $_.PNPDeviceID -match "PCI" }
        $vendors = @()
        
        if (-not $gpus) {
            Write-Host "  [-] No dedicated PCI GPU detected. Skipping GPU automation." -ForegroundColor Red
            $gpuAuto = 'N'
        } else {
            foreach ($gpu in $gpus) {
                if ($gpu.PNPDeviceID -match "VEN_10DE") { $vendors += "NVIDIA" }
                elseif ($gpu.PNPDeviceID -match "VEN_1002") { $vendors += "AMD" } # Covers both AMD dGPU and APUs
                elseif ($gpu.PNPDeviceID -match "VEN_8086") { $vendors += "INTEL" } # Covers Intel iGPU and Arc dGPU
            }
            $vendors = $vendors | Select-Object -Unique
            Write-Host "  [+] Detected GPU Vendors: $($vendors -join ', ')" -ForegroundColor Green
        }
        
        if ($vendors.Count -gt 0 -and $gpuAuto -eq 'Y') {
            Write-Host "`n[+] Preparing Automated GPU Driver Handoff..." -ForegroundColor Green
            
            # 2. Ensure Chocolatey and DDU are installed early
            if (-not (Get-Command choco -ErrorAction SilentlyContinue)) {
                Write-Host "  -> Installing Chocolatey to fetch DDU..." -ForegroundColor Gray
                Set-ExecutionPolicy Bypass -Scope Process -Force
                [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
                iex ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
            }
            if (-not (Get-Command ddu -ErrorAction SilentlyContinue)) {
                Write-Host "  -> Installing DDU via Chocolatey..." -ForegroundColor Gray
                choco install ddu -y --no-progress
            }

            # 3. Create WOS Staging Directory
            if (-not (Test-Path "C:\Temp")) { New-Item -Path "C:\Temp" -ItemType Directory -Force | Out-Null }
            New-Item -Path $wosDir -ItemType Directory -Force | Out-Null
            
            # 4. Download Latest Drivers directly from Manufacturers via winget
            foreach ($vendor in $vendors) {
                Write-Host "  -> Downloading latest official $vendor driver..." -ForegroundColor Gray
                switch ($vendor) {
                    "NVIDIA" { winget download --id "Nvidia.GeForceExperience" -e --download-directory "$wosDir" --accept-source-agreements --accept-package-agreements --silent | Out-Null }
                    "AMD"    { winget download --id "AMD.Software.AdrenalinEdition" -e --download-directory "$wosDir" --accept-source-agreements --accept-package-agreements --silent | Out-Null }
                    "INTEL"  { winget download --id "Intel.IntelDriverAndSupportAssistant" -e --download-directory "$wosDir" --accept-source-agreements --accept-package-agreements --silent | Out-Null }
                }
            }
            
            # 5. Locate the downloaded executables
            $driverFiles = Get-ChildItem -Path $wosDir -Include *.exe, *.msi -Recurse
            
            if (-not $driverFiles) {
                Write-Host "  [-] Failed to download drivers via winget. Aborting GPU automation." -ForegroundColor Red
                Remove-Item -Path $wosDir -Recurse -Force -ErrorAction SilentlyContinue
                $gpuAuto = 'N'
            } else {
                Write-Host "  [+] Drivers downloaded successfully." -ForegroundColor Green
                
                # 6. Create the Post-Reboot Handoff Script
                $postRebootScript = @"
# --- WOS Post-Reboot GPU Install & Cleanup Script ---
`$wosDir = "C:\Temp\WOS"
`$log = "C:\Temp\gpu_install_log.txt"

"Starting driver installs at $(Get-Date)" | Out-File `$log
`$drivers = Get-ChildItem -Path `$wosDir -Include *.exe, *.msi -Recurse

foreach (`$driver in `$drivers) {
    # Determine silent arguments based on vendor/file name
    if (`$driver.Name -match "nvidia|geforce|rtx") { `$args = "/s /noreboot" }
    elseif (`$driver.Name -match "amd|radeon|adrenalin") { `$args = "/S" }
    elseif (`$driver.Name -match "intel|dsa") { `$args = "/s /quiet" }
    else { `$args = "/S /s /quiet" }
    
    "Installing: `$(`$driver.Name) with args: `$args" | Out-File `$log -Append
    Start-Process -FilePath `$driver.FullName -ArgumentList `$args -Wait -PassThru | Out-File `$log -Append
}
"Installs finished at $(Get-Date)" | Out-File `$log -Append

# --- CLEANUP: Remove Task, Log, and WOS Directory ---
Unregister-ScheduledTask -TaskName "WOS_GPU_Install" -Confirm:`$false -ErrorAction SilentlyContinue
Remove-Item -Path `$log -Force -ErrorAction SilentlyContinue
Remove-Item -Path `$wosDir -Recurse -Force -ErrorAction SilentlyContinue

# --- RESUME: Relaunch main script to finish debloat/apps ---
Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -SkipGPUSetup" -Verb RunAs
"@
                $postRebootScript | Out-File "$wosDir\PostReboot.ps1" -Encoding UTF8
                
                # 7. Register Scheduled Task to run on next logon as SYSTEM
                $action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$wosDir\PostReboot.ps1`""
                $trigger = New-ScheduledTaskTrigger -AtLogOn
                $principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -RunLevel Highest
                Register-ScheduledTask -TaskName "WOS_GPU_Install" -Action $action -Trigger $trigger -Principal $principal -Force | Out-Null
                
                Write-Host "`n[!] HANDOFF CONFIGURED SUCCESSFULLY." -ForegroundColor Cyan
                Write-Host "DDU is about to launch. In DDU:" -ForegroundColor Yellow
                Write-Host "  1. Ensure 'Prevent Windows 10/11 from downloading drivers' is CHECKED." -ForegroundColor Yellow
                Write-Host "  2. Click 'Clean and restart'." -ForegroundColor Yellow
                Write-Host "The system will reboot, install the drivers silently, clean up the WOS folder, and resume this script.`n" -ForegroundColor Yellow
                
                # 8. Launch DDU
                $dduPath = Get-ChildItem -Path "C:\Program Files", "C:\Program Files (x86)", "C:\ProgramData\chocolatey" -Recurse -Filter "DDU.exe" -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
                if ($dduPath) {
                    Start-Process $dduPath
                } else {
                    Write-Host "[-] Could not find DDU.exe automatically. Please launch it manually from the Start Menu." -ForegroundColor Red
                }
                
                # Exit main script, DDU will handle the reboot
                Write-Host "`nMain script pausing. System will reboot via DDU." -ForegroundColor Cyan
                exit
            }
        }
    }
    
    # If No or Unknown GPU, ensure WOS is cleaned up just in case
    if (Test-Path $wosDir) { Remove-Item -Path $wosDir -Recurse -Force -ErrorAction SilentlyContinue }
} else {
    Write-Host "`n[+] Resuming script post-reboot (GPU Setup Skipped)..." -ForegroundColor Green
}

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
# 4. REGISTRY OPTIMIZATIONS (Privacy & Tech2Geek Best Practices)
# =================================================================================================
Write-Host "`n[+] Applying Registry Optimizations (Privacy, Gaming, Explorer)..." -ForegroundColor Green

# --- Gaming & Graphics ---
New-Item -Path "HKCU:\Software\Microsoft\GameBar" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Microsoft\GameBar" -Name "AutoGameModeEnabled" -Value 1 -Type DWORD -Force

New-Item -Path "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" -Force | Out-Null
Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" -Name "HwSchMode" -Value 2 -Type DWORD -Force # Hardware-Accelerated GPU Scheduling

# --- Mouse Settings ---
Set-ItemProperty -Path "HKCU:\Control Panel\Mouse" -Name "MouseSpeed" -Value "0" -Force
Set-ItemProperty -Path "HKCU:\Control Panel\Mouse" -Name "MouseThreshold1" -Value "0" -Force
Set-ItemProperty -Path "HKCU:\Control Panel\Mouse" -Name "MouseThreshold2" -Value "0" -Force

# --- Memory Integrity (Core Isolation) ---
reg.exe add "HKEY_LOCAL_MACHINE\SYSTEM\ControlSet001\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity" /t "REG_DWORD" /v "Enabled" /d "00000000" /f | Out-Null

# --- File Explorer Optimizations ---
$explorerPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
Set-ItemProperty -Path $explorerPath -Name "UseCompactMode" -Value 1 -Force
Set-ItemProperty -Path $explorerPath -Name "Hidden" -Value 1 -Force
Set-ItemProperty -Path $explorerPath -Name "ShowFullPath" -Value 1 -Force
Set-ItemProperty -Path $explorerPath -Name "HideFileExt" -Value 0 -Force
Set-ItemProperty -Path $explorerPath -Name "ShowSyncProviderNotifications" -Value 0 -Force

# --- Desktop Icon Settings ---
$desktopIcons = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel"
New-Item -Path $desktopIcons -Force | Out-Null
Set-ItemProperty -Path $desktopIcons -Name "{20D04FE0-3AEA-1069-A2D8-08002B30309D}" -Value 0 -Force # This PC
Set-ItemProperty -Path $desktopIcons -Name "{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}" -Value 0 -Force # Control Panel
Set-ItemProperty -Path $desktopIcons -Name "{59031a47-3f72-44a7-89c5-5595fe6b30ee}" -Value 0 -Force # User Files

# --- Disable Sticky Keys interference ---
Set-ItemProperty -Path "HKCU:\Control Panel\Accessibility\StickyKeys" -Name "Flags" -Value "506" -Force

# --- Enable Storage Sense ---
New-Item -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy" -Name "01" -Value 1 -Type DWORD -Force

# --- Disable Notifications & Actions ---
New-Item -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications" -Name "ToastEnabled" -Value 0 -Type DWORD -Force

# --- Tech2Geek Privacy Recommendations ---
# 1. Limit Diagnostic Data to "Required" only
New-Item -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection" -Force | Out-Null
Set-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection" -Name "AllowTelemetry" -Value 1 -Type DWORD -Force

# 2. Disable Personalized Offers / Tailored Experiences
New-Item -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy" -Name "TailoredExperiencesWithDiagnosticDataEnabled" -Value 0 -Type DWORD -Force

# 3. Disable Advertising ID
New-Item -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo" -Name "Enabled" -Value 0 -Type DWORD -Force

# 4. Disable Online Speech Recognition
New-Item -Path "HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy" -Name "HasAccepted" -Value 0 -Type DWORD -Force

# 5. Disable Inking & Typing Personalization
New-Item -Path "HKCU:\Software\Microsoft\InputPersonalization" -Force | Out-Null
Set-ItemProperty -Path "HKCU:\Software\Microsoft\InputPersonalization" -Name "RestrictImplicitInkCollection" -Value 1 -Type DWORD -Force
Set-ItemProperty -Path "HKCU:\Software\Microsoft\InputPersonalization" -Name "RestrictImplicitTextCollection" -Value 1 -Type DWORD -Force

# 6. Disable Activity History
New-Item -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" -Force | Out-Null
Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" -Name "EnableActivityFeed" -Value 0 -Type DWORD -Force
Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" -Name "PublishUserActivities" -Value 0 -Type DWORD -Force

# 7. Disable Peer-to-Peer Delivery Optimization
New-Item -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization" -Force | Out-Null
Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization" -Name "DODownloadMode" -Value 0 -Type DWORD -Force

Write-Host "  [+] Registry optimizations applied." -ForegroundColor Green

# =================================================================================================
# 5. SERVICES & FEATURES
# =================================================================================================
Write-Host "`n[+] Configuring Services & Features..." -ForegroundColor Green

# Disable Distributed Link Tracking Client
Set-Service -Name TrkWks -StartupType Disabled
Stop-Service -Name TrkWks -Force -ErrorAction SilentlyContinue

# Disable Virtual Machine Platform
Disable-WindowsOptionalFeature -Online -FeatureName VirtualMachinePlatform -NoRestart -ErrorAction SilentlyContinue

# =================================================================================================
# 6. POWER PLAN
# =================================================================================================
Write-Host "`n[+] Setting Power Plan to High Performance..." -ForegroundColor Green
powercfg -setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c

# =================================================================================================
# 7. APPLICATION INSTALLATION (CHOCOLATEY)
# =================================================================================================
Write-Host "`n[+] Installing Chocolatey Package Manager..." -ForegroundColor Green
if (-not (Get-Command choco -ErrorAction SilentlyContinue)) {
    Set-ExecutionPolicy Bypass -Scope Process -Force
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
    iex ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
}

Write-Host "`n[+] Installing Standard Applications via Chocolatey..." -ForegroundColor Green
$apps = @(
    "chocolateygui",       # Chocolatey GUI (Graphical interface for managing packages)
    "hwinfo",              # HWiNFO (Comprehensive system information and hardware monitoring)
    "wintree",             # WizTree (Lightning-fast disk space analyzer)
    "voicemeeter",         # Voicemeeter Banana (Virtual audio mixer and routing)
    "winaero-tweaker",     # Winaero Tweaker (Advanced Windows customization and hidden settings)
    "7zip",                # 7-Zip (File archiver with a high compression ratio)
    "notepadplusplus",     # Notepad++ (Advanced, lightweight text and code editor)
    "ccleaner",            # CCleaner (System optimization and temporary file cleaning tool)
    "keepassxc",           # KeePassXC (Secure, offline, cross-platform password manager)
    "rufus",               # Rufus (USB bootable drive creation utility)
    "ddu",                 # DDU (Display Driver Uninstaller for clean GPU driver removal)
    "tailscale"            # Tailscale (Zero-config VPN for secure remote access)
)

foreach ($app in $apps) {
    Write-Host "  -> Installing $app..." -ForegroundColor Gray
    choco install $app -y --no-progress
}

# --- Configure Chocolatey Auto-Updates ---
Write-Host "`n[+] Configuring Chocolatey for Automatic Updates on Reboot/Logon..." -ForegroundColor Green
choco feature enable -n=allowGlobalConfirmation | Out-Null
$chocoAction = New-ScheduledTaskAction -Execute "choco.exe" -Argument "upgrade all -y"
$chocoTrigger = New-ScheduledTaskTrigger -AtLogOn
$chocoPrincipal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -RunLevel Highest
Register-ScheduledTask -TaskName "Chocolatey_AutoUpdate" -Action $chocoAction -Trigger $chocoTrigger -Principal $chocoPrincipal -Description "Automatically updates all Chocolatey packages on user logon" -Force | Out-Null
Write-Host "  [+] Chocolatey auto-update scheduled task created successfully." -ForegroundColor Green

# --- Install O&O ShutUp10++ ---
Write-Host "`n[+] Installing O&O ShutUp10++ for advanced privacy management..." -ForegroundColor Green
$ooshutupUrl = "https://dl5.oo-software.com/files/ooshutup10/OOSU10.exe"
# Store in WOS if it exists (meaning we are in the post-reboot phase), otherwise standard Temp
$ooshutupDir = if (Test-Path $wosDir) { $wosDir } else { $env:TEMP }
$ooshutupPath = Join-Path $ooshutupDir "OOSU10.exe"
$desktopPath = [Environment]::GetFolderPath("Desktop")
$shortcutPath = Join-Path $desktopPath "O&O ShutUp10++.lnk"

try {
    Invoke-WebRequest -Uri $ooshutupUrl -OutFile $ooshutupPath -UseBasicParsing
    
    $WshShell = New-Object -ComObject WScript.Shell
    $Shortcut = $WshShell.CreateShortcut($shortcutPath)
    $Shortcut.TargetPath = $ooshutupPath
    $Shortcut.WorkingDirectory = $ooshutupDir
    $Shortcut.Description = "O&O ShutUp10++ (Run as Admin to apply recommended privacy settings)"
    $Shortcut.Save()
    
    Write-Host "  [+] O&O ShutUp10++ downloaded and shortcut created on Desktop." -ForegroundColor Green
} catch {
    Write-Host "  [-] Failed to download O&O ShutUp10++." -ForegroundColor Red
}

Write-Host "`n[!] REMINDER: Manually download and install the following if needed:" -ForegroundColor Yellow
Write-Host "  - Specific Network/WiFi/BT Drivers (if not natively supported by Windows)" -ForegroundColor White

# =================================================================================================
# 8. SYSTEM MAINTENANCE & HEALTH (Moved to End)
# =================================================================================================
Write-Host "`n[+] Running System Maintenance (Disk Cleanup, Optimize, SFC, DISM)..." -ForegroundColor Green
Write-Host "    Note: This section may take several minutes to complete." -ForegroundColor Gray

Start-Process cleanmgr -ArgumentList "/autoclean" -Wait -WindowStyle Hidden
Optimize-Volume -DriveLetter C -ReTrim -Verbose -ErrorAction SilentlyContinue

Write-Host "  -> Running SFC /scannow..." -ForegroundColor Gray
sfc.exe /scannow | Out-Host

Write-Host "  -> Running DISM RestoreHealth..." -ForegroundColor Gray
dism.exe /Online /Cleanup-Image /RestoreHealth | Out-Host

Write-Host "  -> Running DISM StartComponentCleanup /ResetBase..." -ForegroundColor Gray
dism.exe /Online /Cleanup-Image /StartComponentCleanup /ResetBase | Out-Host

# =================================================================================================
# 9. FINAL CLEANUP & COMPLETION
# =================================================================================================
# Final sweep to ensure no WOS files are left behind if the script finishes normally
if (Test-Path $wosDir) { 
    Remove-Item -Path $wosDir -Recurse -Force -ErrorAction SilentlyContinue 
}

Write-Host "`n========================================================================" -ForegroundColor Cyan
Write-Host "  DEPLOYMENT SCRIPT COMPLETED SUCCESSFULLY" -ForegroundColor Cyan
Write-Host "========================================================================" -ForegroundColor Cyan
Write-Host "A system reboot is required to apply all changes (especially DISM, Registry, and Features)." -ForegroundColor Yellow
Write-Host "Don't forget to open O&O ShutUp10++ from the Desktop and apply recommended settings!" -ForegroundColor Yellow

$reboot = Read-Host "Do you want to reboot the system now? (Y/N)"
if ($reboot -eq 'Y' -or $reboot -eq 'y') {
    Write-Host "Rebooting system in 5 seconds..." -ForegroundColor Red
    Start-Sleep -Seconds 5
    Restart-Computer -Force
} else {
    Write-Host "Please remember to manually reboot the system before delivering to the customer." -ForegroundColor Yellow
}
