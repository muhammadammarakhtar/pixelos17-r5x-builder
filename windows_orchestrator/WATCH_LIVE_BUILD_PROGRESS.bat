@echo off
title PixelOS 17 (r5x) - LIVE Cloud Build, Siso Progress, Download & Auto-Teardown Viewer
color 0A
cls
echo ================================================================================
echo   PIXELOS ANDROID 17 (Realme 5s / r5x) - LIVE END-TO-END BUILD SPECTATOR
echo   - Mode: Read-only tmux live stream (-r) -- safe to type or close anytime!
echo   - Covers: VM Boot ^> Repo Sync ^> Core FP Gate ^> Siso Build ^> Download ^> Unlink
echo ================================================================================
echo.

:wait_for_vm
powershell.exe -NoProfile -Command "if ((Test-Path 'C:\r5x_pixelos17\build_finished.flag') -and ((Get-Content 'C:\r5x_pixelos17\build_finished.flag' -Raw).Trim() -eq 'COMPLETE')) { exit 0 } else { exit 1 }"
if %ERRORLEVEL% EQU 0 goto show_download_teardown
if not exist "C:\r5x_pixelos17\current_vm_ip.txt" (
    echo [Waiting] Provisioning GCP VM ^& starting tmux build session...
    if exist "C:\r5x_pixelos17\live_orchestrator.log" powershell.exe -NoProfile -Command "Get-Content 'C:\r5x_pixelos17\live_orchestrator.log' -Tail 8"
    timeout /t 4 >nul
    goto wait_for_vm
)

set "VM_IP="
set /p VM_IP=<"C:\r5x_pixelos17\current_vm_ip.txt"
if "%VM_IP%"=="" (
    timeout /t 3 >nul
    goto wait_for_vm
)

:reconnect_loop
powershell.exe -NoProfile -Command "if ((Test-Path 'C:\r5x_pixelos17\build_finished.flag') -and ((Get-Content 'C:\r5x_pixelos17\build_finished.flag' -Raw).Trim() -eq 'COMPLETE')) { exit 0 } else { exit 1 }"
if %ERRORLEVEL% EQU 0 goto show_download_teardown
echo [Connecting] Attaching live read-only view to pixelos17-monster (%VM_IP%)...
ssh.exe -tt -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=15 -o ServerAliveCountMax=3 -i "%USERPROFILE%\.ssh\gcp_pixelos_ed25519" ammar_gcp_pixelos@%VM_IP% "if tmux has-session -t pos17 2>/dev/null; then cat ~/credit_watchdog.status 2>/dev/null; sleep 1; tmux attach -t pos17 -r; elif grep -q 'BUILD_COMPLETE_MARKER_SUCCESS' ~/pixelos17_build.log 2>/dev/null; then exit 0; else exit 99; fi"
powershell.exe -NoProfile -Command "if ((Test-Path 'C:\r5x_pixelos17\build_finished.flag') -and ((Get-Content 'C:\r5x_pixelos17\build_finished.flag' -Raw).Trim() -eq 'COMPLETE')) { exit 0 }; $log = 'C:\r5x_pixelos17\live_orchestrator.log'; if ((Test-Path $log) -and (Select-String -Path $log -Pattern '\[Monitor\] BUILD_COMPLETE_MARKER_SUCCESS detected!|ALL_CLOUD_WORK_AND_TEARDOWN_100_PERCENT_COMPLETE' -Quiet)) { exit 0 } else { exit 1 }"
if %ERRORLEVEL% EQU 0 goto show_download_teardown
timeout /t 4 >nul
goto wait_for_vm

:show_download_teardown
cls
echo ================================================================================
echo   CLOUD BUILD COMPLETE! STREAMING LIVE ROM DOWNLOAD, SHA-256 ^& GCP TEARDOWN...
echo ================================================================================
echo.
powershell.exe -NoProfile -Command "$log = 'C:\r5x_pixelos17\live_orchestrator.log'; if (Test-Path $log) { Get-Content $log -Tail 50 -Wait }"
pause
