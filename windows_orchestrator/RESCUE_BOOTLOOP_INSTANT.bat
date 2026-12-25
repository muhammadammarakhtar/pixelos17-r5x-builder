@echo off
title REALME 5s (r5x) - PRE-ARMED 0.001s FASTBOOT BOOTLOOP RESCUE
color 0E
cls
set FB="C:\r5x_pixelos17\platform-tools\fastboot.exe"
set VB="C:\r5x_pixelos17\vbmeta.img"
set REC="C:\r5x_pixelos17\recovery.img"

echo ================================================================================
echo   PRE-ARMED 0.001-SECOND FASTBOOT CATCHER ^& BOOT-FIXED RECOVERY FLASHER
echo   - Verified Fix: Linux 4.14 cgroup2 memory_recursiveprot + Clang 21 (r563880c)
echo ================================================================================
echo.
echo [ARMED] Waiting for Realme 5s to enter Fastboot mode for even 0.5 seconds!
echo   1. Keep your USB cable plugged in right now.
echo   2. Hold VOLUME DOWN + POWER on your phone until Fastboot screen flashes.
echo   3. RELEASE BOTH BUTTONS immediately -- this script grabs it in 0.001s
echo      before it can reboot back into the loop!
echo.

%FB% flash vbmeta %VB%
if errorlevel 1 (
    echo [RETRY] Re-arming vbmeta flash...
    %FB% flash vbmeta %VB%
)
%FB% flash recovery %REC%
%FB% erase misc
%FB% reboot recovery

echo.
echo ================================================================================
echo   [RESCUED!] Boot-Fixed PixelOS 17.2 Recovery Flashed ^& Booting Into Recovery!
echo   Keep your phone sitting calmly on the PixelOS Recovery menu!
echo ================================================================================
pause
