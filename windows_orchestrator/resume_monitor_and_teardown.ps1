$ErrorActionPreference = "Continue"
$gcloud = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\gcloud_portable\google-cloud-sdk\bin\gcloud.cmd"
$proj = "project-4eb0cf4b-67ee-40cb-b5f"
$activeZone = "us-central1-a"
$destDir = "C:\r5x_pixelos17"
$orchLog = "$destDir\live_orchestrator.log"
$ipFile = "$destDir\current_vm_ip.txt"
$finFlag = "$destDir\build_finished.flag"
$key = "$HOME\.ssh\gcp_pixelos_ed25519"
$sshOpts = @("-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null", "-o", "LogLevel=ERROR", "-o", "ConnectTimeout=15", "-i", $key)

Remove-Item -Force $finFlag -ErrorAction SilentlyContinue

function Log($msg) {
    $line = "[$(Get-Date -Format 'HH:mm:ss')] $msg"
    Write-Host $line
    Add-Content -Path $orchLog -Value $line -Encoding UTF8
}

function Wait-For-LocalInternet {
    while ($true) {
        try {
            $addrs = [System.Net.Dns]::GetHostAddresses("compute.googleapis.com")
            if ($addrs.Count -gt 0) { return }
        } catch {}
        Log "[Network] Local PC Wi-Fi temporarily offline; waiting 20s to reconnect..."
        Start-Sleep -Seconds 20
    }
}

function Stop-PreserveFinishedBuild($zone) {
    Wait-For-LocalInternet
    Log "[PRESERVE-BUILD GUARD] STOPPING (NOT deleting!) pixelos17-monster in $zone to drop CPU/RAM cost to INR 0/hr while keeping 100% of progress & ROM artifacts safe on disk!"
    if ($zone) {
        & $gcloud compute instances stop pixelos17-monster --zone=$zone --project=$proj --quiet 2>&1 | ForEach-Object { Log "  $_" }
    }
}

function Resolve-Or-Wake-VM {
    Wait-For-LocalInternet
    $raw = (& $gcloud compute instances describe pixelos17-monster --zone=$activeZone --project=$proj --format="csv[no-heading](status,networkInterfaces[0].accessConfigs[0].natIP)" 2>$null | Select-Object -First 1)
    if (-not $raw) {
        Log "[FATAL] pixelos17-monster instance not found in $activeZone!"
        exit 1
    }
    $parts = $raw.Trim() -split ","
    $st = $parts[0].Trim()
    $liveIp = if ($parts.Count -gt 1) { $parts[1].Trim() } else { "" }
    if ($st -eq "TERMINATED" -or $st -eq "STOPPED" -or $st -eq "STOPPING") {
        if ($st -eq "STOPPING") {
            Log "[Wake] pixelos17-monster is STOPPING; waiting 25s before starting..."
            Start-Sleep -Seconds 25
        }
        Log "[Wake] pixelos17-monster was auto-stopped ($st) at INR 0/hr; starting VM to inspect/download..."
        & $gcloud compute instances start pixelos17-monster --zone=$activeZone --project=$proj --quiet 2>&1 | ForEach-Object { Log "  $_" }
        Start-Sleep -Seconds 15
        $raw = (& $gcloud compute instances describe pixelos17-monster --zone=$activeZone --project=$proj --format="csv[no-heading](status,networkInterfaces[0].accessConfigs[0].natIP)" 2>$null | Select-Object -First 1)
        $parts = $raw.Trim() -split ","
        $liveIp = if ($parts.Count -gt 1) { $parts[1].Trim() } else { "" }
    }
    if ($liveIp -match "^\d+\.\d+\.\d+\.\d+$") {
        Set-Content -Path $ipFile -Value $liveIp -NoNewline -Encoding Ascii
        return $liveIp
    }
    return (Get-Content $ipFile -Raw -ErrorAction SilentlyContinue).Trim()
}

function Download-VerifiedFile($remoteIp, $zone, $remotePath, $localPath, $expectedSha, $remoteMB) {
    $fileName = [System.IO.Path]::GetFileName($localPath)
    if (Test-Path $localPath) {
        Move-Item -Force $localPath "$localPath.prev_bak" -ErrorAction SilentlyContinue
    }
    for ($attempt = 1; $attempt -le 6; $attempt++) {
        Wait-For-LocalInternet
        Remove-Item -Force $localPath -ErrorAction SilentlyContinue
        Log "[Download] Downloading $fileName ($remoteMB MB, attempt $attempt via direct scp.exe)..."

        $stopEvent = [System.Threading.ManualResetEventSlim]::new($false)
        $rs = [powershell]::Create().AddScript({
            param($lp, $rmb, $ol, $se)
            while (-not $se.IsSet) {
                Start-Sleep -Seconds 5
                if ($se.IsSet) { break }
                if (Test-Path $lp) {
                    $len = (Get-Item $lp -ErrorAction SilentlyContinue).Length
                    $cmb = [math]::Round($len / 1MB, 1)
                    $pct = [math]::Min(99.9, [math]::Round(($cmb / $rmb) * 100.0, 1))
                    $msg = "[$(Get-Date -Format 'HH:mm:ss')]   -> Progress: $cmb MB / $rmb MB ($pct%)"
                    Add-Content -Path $ol -Value $msg -Encoding UTF8 -ErrorAction SilentlyContinue
                }
            }
        }).AddArgument($localPath).AddArgument($remoteMB).AddArgument($orchLog).AddArgument($stopEvent)
        $asyncHandle = $rs.BeginInvoke()

        try {
            & scp.exe @sshOpts "ammar_gcp_pixelos@${remoteIp}:${remotePath}" "$localPath"
            $scpExit = $LASTEXITCODE
        } finally {
            $stopEvent.Set()
            try { $rs.EndInvoke($asyncHandle) | Out-Null } catch {}
            $rs.Dispose()
            $stopEvent.Dispose()
        }

        if (($scpExit -ne 0 -or -not (Test-Path $localPath)) -and $zone) {
            Log "[Download] Direct scp exit=$scpExit; trying gcloud compute scp fallback..."
            & $gcloud compute scp --zone=$zone --project=$proj "ammar_gcp_pixelos@pixelos17-monster:${remotePath}" "$localPath" --quiet
        }

        if (Test-Path $localPath) {
            Log "[Verify] Computing SHA-256 of $fileName via .NET SHA256..."
            $actualHash = ""
            try {
                $shaObj = [System.Security.Cryptography.SHA256]::Create()
                $fs = [System.IO.File]::OpenRead($localPath)
                try {
                    $hashBytes = $shaObj.ComputeHash($fs)
                    $actualHash = ([BitConverter]::ToString($hashBytes) -replace "-", "").ToLower()
                } finally {
                    $fs.Dispose()
                    $shaObj.Dispose()
                }
            } catch {
                Log "[Verify] Exception hashing ${localPath}: $_"
            }
            $expClean = if ($expectedSha) { ([string]$expectedSha).Trim().ToLower() } else { "" }
            if ($actualHash -and $expClean -and ($actualHash -eq $expClean)) {
                Log "[Verify] 100% SHA-256 MATCH: $fileName = $actualHash"
                Remove-Item -Force "$localPath.prev_bak" -ErrorAction SilentlyContinue
                return $true
            } else {
                Log "[Verify] Hash mismatch for ${fileName}: expected '$expClean', got '$actualHash'"
            }
        }
        Start-Sleep -Seconds 10
    }
    if (Test-Path "$localPath.prev_bak") {
        Move-Item -Force "$localPath.prev_bak" $localPath -ErrorAction SilentlyContinue
    }
    return $false
}

$ip = Resolve-Or-Wake-VM
Log "=== Resumed Preserve-On-Stop Monitor Attached to pixelos17-monster ($ip) ==="

$sshFailCount = 0
while ($true) {
    $netOk = $false
    try {
        if ([System.Net.Dns]::GetHostAddresses("compute.googleapis.com").Count -gt 0) { $netOk = $true }
    } catch {}
    if (-not $netOk) {
        Log "[Monitor] Local PC Wi-Fi temporarily offline (cloud VM continues building safely); rechecking in 30s..."
        Start-Sleep -Seconds 30
        continue
    }

    $statusOut = & ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "if grep -q 'BUILD_COMPLETE_MARKER_SUCCESS' ~/pixelos17_build.log 2>/dev/null; then echo 'STATE:COMPLETE'; elif tmux has-session -t pos17 2>/dev/null; then echo 'STATE:RUNNING'; tail -n 1 ~/pixelos17_build.log 2>/dev/null; cat ~/credit_watchdog.status 2>/dev/null; else echo 'STATE:FAILED'; tail -n 100 ~/pixelos17_build.log 2>/dev/null; fi"
    if ($LASTEXITCODE -ne 0) {
        $stillOnline = $false
        try {
            if ([System.Net.Dns]::GetHostAddresses("compute.googleapis.com").Count -gt 0) { $stillOnline = $true }
        } catch {}
        if (-not $stillOnline) {
            Log "[Monitor] Local PC Wi-Fi dropped during SSH poll; waiting 30s..."
            Start-Sleep -Seconds 30
            continue
        }
        $sshFailCount++
        Log "[Monitor] Transient SSH check failure #$sshFailCount (PC online)"
        if ($sshFailCount -eq 3) {
            $ip = Resolve-Or-Wake-VM
        }
        if ($sshFailCount -ge 20) {
            Log "[FATAL] SSH failed 20 consecutive times while PC online! Stopping VM (preserving 100% of build on disk)..."
            Set-Content -Path $finFlag -Value "STOPPED_PRESERVED_SSH_LOSS" -Encoding Ascii
            Stop-PreserveFinishedBuild $activeZone
            exit 2
        }
        Start-Sleep -Seconds 30
        continue
    }
    $sshFailCount = 0
    $joined = ($statusOut -join "`n")
    if ($joined -match "STATE:COMPLETE") {
        Log "[Monitor] BUILD_COMPLETE_MARKER_SUCCESS detected!"
        break
    }
    if ($joined -match "STATE:FAILED") {
        Log "[AUTO-HEAL WAKEUP] Build session hit an error while PC online! Keeping VM warm & 100% data preserved and waking agent immediately to fix & resume:"
        $statusOut | ForEach-Object { Log "  $_" }
        exit 3
    }
    $progressLine = ($statusOut | Where-Object { $_ -notmatch "^STATE:" } | Select-Object -First 2) -join " | "
    Log $progressLine
    Start-Sleep -Seconds 60
}

Set-Content -Path $finFlag -Value "COMPLETE" -Encoding Ascii
Wait-For-LocalInternet
$prodOut = (& ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "if [ -f /ssd_out/target/product/r5x/SHA256SUMS.txt ]; then echo /ssd_out/target/product/r5x; else echo /mnt/srcdisk/pixelos17/out/target/product/r5x; fi").Trim()
$finalWatchdog = (& ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "cat ~/credit_watchdog.status 2>/dev/null") -join " "
Log "[Download] Output Dir: $prodOut | Final Credit Watchdog: $finalWatchdog"

for ($sTry = 1; $sTry -le 6; $sTry++) {
    Wait-For-LocalInternet
    & scp.exe @sshOpts "ammar_gcp_pixelos@${ip}:${prodOut}/SHA256SUMS.txt" "$destDir\SHA256SUMS.txt"
    if ($LASTEXITCODE -eq 0 -and (Test-Path "$destDir\SHA256SUMS.txt")) { break }
    Start-Sleep -Seconds 10
}
if (-not (Test-Path "$destDir\SHA256SUMS.txt")) {
    Log "[FATAL] Failed to fetch SHA256SUMS.txt after completed build! Stopping VM (preserving finished ROM on disk)..."
    Stop-PreserveFinishedBuild $activeZone
    exit 4
}

$sumLines = Get-Content "$destDir\SHA256SUMS.txt" | Where-Object { $_.Trim() -ne "" }
foreach ($line in $sumLines) {
    $parts = $line.Trim() -split "\s+", 2
    $expectedHash = $parts[0].ToLower()
    $fileName = $parts[1].Trim()
    $localPath = Join-Path $destDir $fileName
    $remoteBytesRaw = (& ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "stat -c %s ${prodOut}/${fileName} 2>/dev/null").Trim()
    $remoteMB = if ($remoteBytesRaw -match "^\d+$") { [math]::Max(0.1, [math]::Round([double]$remoteBytesRaw / 1MB, 1)) } else { 100.0 }

    if (-not (Download-VerifiedFile $ip $activeZone "${prodOut}/${fileName}" $localPath $expectedHash $remoteMB)) {
        Log "[FATAL] Could not download & verify $fileName after 6 attempts + gcloud fallback! Stopping VM (preserving finished ROM on disk)..."
        Stop-PreserveFinishedBuild $activeZone
        exit 5
    }
}

# STRICT USER RULE: STOP VM (INR 0/hr compute cost; DO NOT delete VM/disks yet!) until user successfully flashes via adb sideload!
Stop-PreserveFinishedBuild $activeZone

$newRom = ($sumLines | ForEach-Object { ($_ -split "\s+", 2)[1].Trim() } | Where-Object { $_ -like "PixelOS_r5x-*.zip" -and $_ -notlike "*Recovery-Sideload*" } | Select-Object -First 1)
foreach ($batName in @("FLASH_FIXED_PIXELOS17.bat", "UPGRADE_KEEP_DATA_PIXELOS17.bat")) {
    $batPath = Join-Path $destDir $batName
    if ($newRom -and (Test-Path $batPath)) {
        $bat = Get-Content $batPath -Raw
        $bat = [regex]::Replace($bat, 'PixelOS_r5x-\d+\.\d+-\d{8}-\d{4}\.zip', $newRom)
        Set-Content -Path $batPath -Value $bat -Encoding Ascii
        Log "[FlashScript] Updated $batName to $newRom"
    }
}

Log "=== ALL_CLOUD_WORK_AND_TEARDOWN_100_PERCENT_COMPLETE ==="
$preFlashGate = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\pixelos17-r5x-builder\windows_orchestrator\verify_kernel_and_boot_preflash.ps1"
if (Test-Path $preFlashGate) {
    Copy-Item -Force $preFlashGate "$destDir\verify_kernel_and_boot_preflash.ps1"
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$destDir\verify_kernel_and_boot_preflash.ps1" $destDir 2>&1 | ForEach-Object { Log "  $_" }
    if ($LASTEXITCODE -ne 0) {
        Log "[FATAL] Pre-flash full kernel & bootimage security gate failed! Blocking flash!"
        exit 6
    }
}
Log "Verified ROM ready at: $destDir\$newRom"
