@echo off
title Realme 5s (r5x) - PixelOS 17 IN-PLACE OTA UPGRADE (Keep Apps ^& Data)
color 0B
set ADB="C:\r5x_pixelos17\platform-tools\adb.exe"
set REC_ZIP="C:\r5x_pixelos17\PixelOS_r5x-17.0-Recovery-Sideload.zip"
set ROM_ZIP="C:\r5x_pixelos17\PixelOS_r5x-17.2-20261225-1548.zip"

echo ==============================================================================
echo  PixelOS Android 17.2 QPR2 (2026-12-05 ASB + Pixel GMS 17.2) - KEEP DATA UPGRADE
echo  Running Mandatory 8-Gate Full Kernel ^& Bootimage Pre-Flash Security Check...
echo ==============================================================================
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\r5x_pixelos17\verify_kernel_and_boot_preflash.ps1" "C:\r5x_pixelos17"
if errorlevel 1 (
    echo [ABORTED] Pre-flash full kernel security gate failed! Nothing was flashed.
    pause
    exit /b 1
)
echo.
echo Rebooting connected Realme 5s into Recovery automatically (if booted in OS)...
%ADB% devices | findstr /R /C:"[0-9a-fA-F][0-9a-fA-F]*[ 	]*device$" >nul
if not errorlevel 1 (
    %ADB% reboot recovery
)

echo.
echo STEP 1 OF 2: UPDATE PIXELOS 17 RECOVERY FIRST
echo  1. Wait for Realme 5s to reach Recovery menu.
echo  2. On phone screen, tap: Apply update -^> Apply from ADB
echo  3. Waiting for ADB sideload mode...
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
echo STEP 2 OF 2: REBOOT TO UPDATED RECOVERY ^& SIDELOAD FIXED ROM (KEEPING DATA)
echo  1. On phone screen: Back -^> Advanced -^> Reboot to recovery
echo  2. Once back in Recovery, tap: Apply update -^> Apply from ADB
echo  3. Waiting for ADB sideload mode...
echo ==============================================================================
timeout /t 5 >nul
:wait_rom
%ADB% devices | findstr /C:"sideload" >nul
if errorlevel 1 (
    timeout /t 2 >nul
    goto wait_rom
)
echo [FOUND] Sideloading %ROM_ZIP% (0%% -^> 100%% live)...
%ADB% sideload %ROM_ZIP%

echo.
echo ==============================================================================
echo STEP 3 OF 3: MANDATORY IN-RECOVERY LIVE HARDWARE OS PRE-BOOT CHECK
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
echo UPGRADE ^& LIVE OS PRE-BOOT CHECK 100%% VERIFIED!
echo  On phone screen, tap: Back -^> Reboot system now!
echo ==============================================================================
pause




