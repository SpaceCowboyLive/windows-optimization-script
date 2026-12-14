# 🚀 Universal System Deployment & De-bloat Template

![PowerShell](https://img.shields.io/badge/PowerShell-5391FE?style=for-the-badge&logo=powershell&logoColor=white)
![Windows](https://img.shields.io/badge/Windows-0078D6?style=for-the-badge&logo=windows&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-green?style=for-the-badge)

[⬇️ **Download script.ps1**](https://raw.githubusercontent.com/SpaceCowboyLive/windows-optimization-script/refs/heads/main/script.ps1)

A comprehensive, modular PowerShell script designed to automate the de-bloating, optimization, and templating of a fresh Windows 10/11 installation. It applies modern privacy best practices, removes unnecessary telemetry, optimizes system settings for performance/gaming, and installs a standardized suite of essential utilities.

## 📑 Table of Contents
- [Quick Start](#-quick-start)
- [Prerequisites](#-prerequisites)
- [Feature Breakdown](#-feature-breakdown)
  - [1. Manual Checklist & BIOS](#1-manual-checklist--bios-verification)
  - [2. Disk Conversion](#2-disk-conversion-optional)
  - [3. Debloat & AI Removal](#3-windows-debloat--ai-removal)
  - [4. Registry & Privacy](#4-registry-optimizations--privacy)
  - [5. Services & Features](#5-services--features-configuration)
  - [6. Power Plan](#6-power-plan-configuration)
  - [7. App Installation & Auto-Updates](#7-application-installation--auto-updates)
  - [8. System Maintenance](#8-system-maintenance--health)
  - [9. GPU Driver Handoff](#9-automated-gpu-driver-handoff)
- [Modularity & Contributing](#-modularity--contributing)

---

## ⚡ Quick Start

1. **[Download the script](https://raw.githubusercontent.com/SpaceCowboyLive/windows-optimization-script/refs/heads/main/script.ps1)** (`script.ps1`).
2. Right-click the Windows Start Button and select **Terminal (Admin)** or **PowerShell (Admin)**.
3. Navigate to the directory where you saved the script and execute:
```powershell
   Set-ExecutionPolicy Bypass -Scope Process -Force
   .\script.ps1
```
4. Follow the on-screen prompts and verify the manual BIOS/Hardware checklist.

---

## 🛠️ Prerequisites

- **Operating System:** Windows 10 or Windows 11.
- **Permissions:** Must be executed in an **Elevated (Administrator)** PowerShell window.
- **Internet Connection:** Required for downloading debloat scripts, Chocolatey packages, and GPU drivers.
- **Execution Policy:** The script automatically bypasses the execution policy for the current process.

---

## 📋 Feature Breakdown

The script is divided into clearly defined, numbered sections. Each section handles a specific domain of the deployment process.

### 1. Manual Checklist & BIOS Verification
Outputs a checklist for the technician to verify hardware-level configurations that cannot be automated via Windows.
- BIOS updates, XMP/EXPO memory profiles, Re-Size BAR, Above 4G Decoding, and CSM settings.
- Physical GPU installation and control panel verifications (HDR, Refresh Rates).

### 2. Disk Conversion (Optional)
> [!WARNING]
> **DANGER:** This section is commented out by default. Uncommenting and running WILL ERASE ALL DATA on the selected disk. Backups are mandatory.

Contains the `diskpart` logic to convert an MBR drive to GPT.

### 3. Windows Debloat & AI Removal
Executes trusted, community-maintained scripts to strip out Windows bloatware and AI integrations.
- **Raphire Win11 Debloat:** Removes pre-installed UWP apps, telemetry, and Edge web widgets.
- **Zoicware RemoveWindowsAI:** Specifically targets and removes Windows Copilot and Recall features.

### 4. Registry Optimizations & Privacy
Applies registry tweaks aligned with modern Windows 11 privacy guidelines (e.g., Tech2Geek best practices).
- **Gaming:** Enables Game Mode and Hardware-Accelerated GPU Scheduling (HAGS).
- **Explorer:** Enables compact view, full paths in title bar, hidden files, and disables sync notifications.
- **Privacy:** Limits telemetry to "Required" only, disables Advertising ID, Tailored Experiences, Online Speech Recognition, Inking/Typing personalization, Activity History, and Peer-to-Peer Delivery Optimization.
- **Security:** Disables Memory Integrity (Core Isolation) for maximum gaming performance.

### 5. Services & Features Configuration
Safely disables unnecessary Windows components without breaking core OS functionality.
- Disables Distributed Link Tracking Client.
- Disables the Virtual Machine Platform (unless needed for WSL2/Docker).

> [!NOTE]
> **Why not disable DiagTrack?** We intentionally avoid disabling the `DiagTrack` service via script to prevent breaking Windows Update, Defender, and troubleshooting. The registry tweaks in Section 4 safely limit the data it sends instead.

### 6. Power Plan Configuration
- Forces the Windows Power Plan to **High Performance** to prevent CPU core parking and aggressive sleep states.

### 7. Application Installation & Auto-Updates
Installs the Chocolatey package manager and deploys a standardized suite of utilities:
- **System/Hardware:** HWiNFO, WizTree, CCleaner, DDU.
- **Productivity:** 7-Zip, Notepad++, KeePassXC, Rufus.
- **Audio/Customization:** Voicemeeter Banana, Winaero Tweaker.
- **Networking:** Tailscale (Zero-config VPN for secure remote access).
- **Privacy:** Downloads O&O ShutUp10++ and creates a desktop shortcut for final telemetry review.

> [!TIP]
> **Automatic Updates:** The script configures Chocolatey to automatically run `choco upgrade all -y` via a background Scheduled Task every time the system boots/logs on, ensuring all installed tools remain up-to-date without manual intervention.

### 8. System Maintenance & Health
> [!IMPORTANT]
> **Time Warning:** This section has been intentionally moved to the end of the script. SFC and DISM scans can take several minutes to complete. Moving them to the end allows the technician to see the UI tweaks and app installations finish quickly.

Runs native Windows maintenance utilities to ensure a clean baseline:
- Automated Disk Cleanup (`cleanmgr /autoclean`).
- SSD ReTrim optimization.
- System File Checker (`sfc /scannow`).
- DISM Image Restore and Component Cleanup (`/ResetBase`).

### 9. Automated GPU Driver Handoff
A zero-prompt, fully automated workflow for clean GPU driver installations.
1. **Detection:** Queries WMI to identify NVIDIA (`VEN_10DE`), AMD (`VEN_1002` - including APUs), and Intel (`VEN_8086` - including Arc/iGPU) hardware.
2. **Retrieval:** Uses `winget` to download the latest official driver packages directly from the manufacturers into a temporary `C:\Temp\WOS` directory.
3. **Handoff:** Generates a hidden post-reboot script and registers a Windows Scheduled Task.
4. **Execution:** Launches DDU. Upon reboot, the task silently installs the drivers, **completely deletes the WOS folder and the Scheduled Task**, and relaunches the main script to finish the remaining deployment steps.

---

## 🧩 Modularity & Contributing

Because the script is modular, adding new features or customizing it for your specific deployment needs is straightforward:

- **Add a new Chocolatey app:** Add the package name and a descriptive comment to the `$apps` array in **Section 7**.
- **Add a new Registry tweak:** Add the `New-Item` and `Set-ItemProperty` commands to **Section 4**.
- **Support a new GPU vendor:** Add the PCI Vendor ID to the WMI detection loop and the corresponding `winget` ID to the `switch` statement in **Section 1.5**.

### 🤝 How to Contribute
Contributions, issues, and feature requests are welcome! 
1. Fork the Project
2. Create your Feature Branch (`git checkout -b feature/AmazingFeature`)
3. Commit your Changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the Branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request

---

<div align="center">

**If this script saved you time, consider giving it a ⭐ on GitHub!**

</div>
