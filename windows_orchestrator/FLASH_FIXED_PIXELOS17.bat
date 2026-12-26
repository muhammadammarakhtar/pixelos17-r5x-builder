@echo off
title Realme 5s (r5x) - PixelOS 17 CLEAN FLASH Automated Installer
color 0A
set ADB="C:\r5x_pixelos17\platform-tools\adb.exe"
set REC_ZIP="C:\r5x_pixelos17\PixelOS_r5x-17.0-Recovery-Sideload.zip"
set ROM_ZIP="C:\r5x_pixelos17\PixelOS_r5x-17.2-20261225-1548.zip"

echo ==============================================================================
echo  PixelOS Android 17.2 QPR2 (2026-12-05 ASB + Pixel GMS 17.2) - CLEAN FLASH
echo  Running Mandatory 8-Gate Full Kernel ^& Bootimage Pre-Flash Security Check...
echo ==============================================================================
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\r5x_pixelos17\verify_kernel_and_boot_preflash.ps1" "C:\r5x_pixelos17"
if errorlevel 1 (
    echo [ABORTED] Pre-flash full kernel security gate failed! Nothing was flashed.
    pause
    exit /b 1
)
echo.
echo STEP 1 OF 3: UPDATE PIXELOS 17 RECOVERY FIRST
echo  1. Boot your Realme 5s into Recovery (hold Power + Volume Down).
echo  2. On phone screen, tap: Apply update -^> Apply from ADB
echo  3. Plug into PC. Waiting for ADB sideload mode...
:wait_rec
%ADB% devices | findstr /C:"sideload" >nul
if errorlevel 1 (
    timeout /t 2 >nul
    goto wait_rec
)
echo [FOUND] Flashing Updated PixelOS 17 Recovery + vbmeta...
%ADB% sideload %REC_ZIP%

echo.
echo ==============================================================================
echo STEP 2 OF 3: REBOOT TO UPDATED RECOVERY ^& FORMAT DATA (CLEAN WIPE)
echo  1. On phone screen: Back -^> Advanced -^> Reboot to recovery
echo  2. Once back in Recovery, tap: Factory reset -^> Format data/factory reset -^> Format data
echo     (Do NOT try to wipe System -- ADB sideload replaces System/Vendor/Product 100%%!)
echo  3. Go back to main menu -^> tap: Apply update -^> Apply from ADB
echo  4. Waiting for ADB sideload mode...
echo ==============================================================================
timeout /t 5 >nul
:wait_rom
%ADB% devices | findstr /C:"sideload" >nul
if errorlevel 1 (
    timeout /t 2 >nul
    goto wait_rom
)
echo [FOUND] Clean-flashing %ROM_ZIP%...
%ADB% sideload %ROM_ZIP%

echo.
echo ==============================================================================
echo STEP 3 OF 4: MANDATORY IN-RECOVERY LIVE HARDWARE OS PRE-BOOT CHECK
echo  (Verifies newly flashed OS, BPF, cgroup2, SELinux ^& HALs BEFORE rebooting!)
echo ==============================================================================
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\r5x_pixelos17\verify_os_boot_in_recovery.ps1" "C:\r5x_pixelos17"
if errorlevel 1 (
    echo [BLOCKED] OS Pre-Boot Check caught an issue! Stay in Recovery -- DO NOT reboot system!
    pause
    exit /b 1
)

echo.
echo ==============================================================================
echo STEP 4 OF 4: FINAL CLEAN FORMAT ^& BOOT (100%% PRE-BOOT VERIFIED!)
echo  1. On phone screen: Back to main menu -^> Factory reset -^> Format data/factory reset
echo  2. Tap: Reboot system now!
echo  First clean boot takes ~3-5 minutes to reach the "Hi there" PixelOS setup screen.
echo ==============================================================================
pause





