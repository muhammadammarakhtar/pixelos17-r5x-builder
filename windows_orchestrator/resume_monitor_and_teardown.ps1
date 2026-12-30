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
    for ($try = 0; $try -lt 5; $try++) {
        try {
            $fsLog = New-Object System.IO.FileStream($orchLog, [System.IO.FileMode]::Append, [System.IO.FileAccess]::Write, [System.IO.FileShare]::ReadWrite)
            $swLog = New-Object System.IO.StreamWriter($fsLog, [System.Text.Encoding]::UTF8)
            $swLog.WriteLine($line)
            $swLog.Flush()
            $swLog.Dispose()
            $fsLog.Dispose()
            break
        } catch { Start-Sleep -Milliseconds 40 }
    }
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

function Compute-LocalSha256([string]$path) {
    if (-not (Test-Path $path)) { return "" }
    $shaObj = [System.Security.Cryptography.SHA256]::Create()
    $fs = [System.IO.File]::OpenRead($path)
    try {
        return ([BitConverter]::ToString($shaObj.ComputeHash($fs)) -replace "-", "").ToLower()
    } finally {
        $fs.Dispose()
        $shaObj.Dispose()
    }
}

function Download-VerifiedFile($remoteIp, $zone, $remotePath, $localPath, $expectedSha, $remoteMB) {
    $fileName = [System.IO.Path]::GetFileName($localPath)
    $expClean = if ($expectedSha) { ([string]$expectedSha).Trim().ToLower() } else { "" }
    $remotePath = ([string]$remotePath) -replace '^~/', '/home/ammar_gcp_pixelos/'
    Wait-For-LocalInternet
    $remoteBytesRaw = (((& ssh.exe -n @sshOpts "ammar_gcp_pixelos@$remoteIp" "stat -c %s '$remotePath' 2>/dev/null") -join "")).Trim()
    $totalBytes = if ($remoteBytesRaw -match "^\d+$") { [int64]$remoteBytesRaw } else { 0L }
    if ($totalBytes -le 0) {
        Log "[Download] Could not query remote file size for $fileName"
        return $false
    }
    $remoteMB = [math]::Max(0.1, [math]::Round([double]$totalBytes / 1MB, 1))

    if ((Test-Path $localPath) -and ((Get-Item $localPath).Length -eq $totalBytes)) {
        if ((Compute-LocalSha256 $localPath) -eq $expClean) {
            Log "[Verify] Already present & 100% SHA-256 MATCH: $fileName = $expClean"
            return $true
        }
        Move-Item -Force $localPath "$localPath.prev_bak" -ErrorAction SilentlyContinue
    } elseif (Test-Path $localPath) {
        $curLen = (Get-Item $localPath).Length
        if ($curLen -gt 0 -and $curLen -lt $totalBytes) {
            $lpSha = Compute-LocalSha256 $localPath
            $rpSha = (((& ssh.exe -n @sshOpts "ammar_gcp_pixelos@$remoteIp" "head -c $curLen '$remotePath' | sha256sum" 2>$null) -join "").Trim() -split "\s+")[0].ToLower()
            if (-not ($lpSha -and $lpSha -eq $rpSha)) {
                Move-Item -Force $localPath "$localPath.prev_bak" -ErrorAction SilentlyContinue
            }
        } else {
            Move-Item -Force $localPath "$localPath.prev_bak" -ErrorAction SilentlyContinue
        }
    }

    for ($attempt = 1; $attempt -le 40; $attempt++) {
        Wait-For-LocalInternet
        $offset = if (Test-Path $localPath) { (Get-Item $localPath).Length } else { 0L }
        if ($offset -ge $totalBytes) { break }
        $startByte1 = $offset + 1L
        Log "[Download] Streaming $fileName from $([math]::Round($offset / 1MB, 1)) MB / $remoteMB MB (attempt $attempt, byte-resumable SSH stream)..."

        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "C:\WINDOWS\System32\OpenSSH\ssh.exe"
        $psi.Arguments = "-o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=10 -o ServerAliveCountMax=3 -i `"$key`" ammar_gcp_pixelos@$remoteIp `"tail -c +$startByte1 '$remotePath'`""
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.CreateNoWindow = $true
        $proc = New-Object System.Diagnostics.Process
        $proc.StartInfo = $psi
        [void]$proc.Start()

        $fMode = if ($offset -gt 0) { [System.IO.FileMode]::Append } else { [System.IO.FileMode]::Create }
        $fs = New-Object System.IO.FileStream($localPath, $fMode, [System.IO.FileAccess]::Write, [System.IO.FileShare]::Read)
        $buf = New-Object byte[] 262144
        $lastLog = [DateTime]::UtcNow
        $curTotal = $offset
        try {
            $bs = $proc.StandardOutput.BaseStream
            while (($read = $bs.Read($buf, 0, $buf.Length)) -gt 0) {
                $fs.Write($buf, 0, $read)
                $curTotal += $read
                if (([DateTime]::UtcNow - $lastLog).TotalSeconds -ge 4.0) {
                    $fs.Flush()
                    $cmb = [math]::Round($curTotal / 1MB, 1)
                    $pct = [math]::Min(99.9, [math]::Round(($curTotal * 100.0) / $totalBytes, 1))
                    Log "  -> Progress: $cmb MB / $remoteMB MB ($pct%)"
                    $lastLog = [DateTime]::UtcNow
                }
            }
        } catch {
            Log "[Download] Stream blip at $([math]::Round($curTotal / 1MB, 1)) MB -- auto-resuming from exact byte..."
        } finally {
            $fs.Flush(); $fs.Dispose()
            if (-not $proc.HasExited) { try { $proc.Kill() } catch {} }
            $proc.Dispose()
        }

        if ((Test-Path $localPath) -and ((Get-Item $localPath).Length -eq $totalBytes)) {
            Log "[Verify] Computing SHA-256 of $fileName via .NET SHA256..."
            $actualHash = Compute-LocalSha256 $localPath
            if ($actualHash -and ($actualHash -eq $expClean)) {
                Log "[Verify] 100% SHA-256 MATCH: $fileName = $actualHash"
                Remove-Item -Force "$localPath.prev_bak" -ErrorAction SilentlyContinue
                return $true
            }
            Log "[Verify] Hash mismatch for ${fileName}: expected '$expClean', got '$actualHash'"
            Remove-Item -Force $localPath -ErrorAction SilentlyContinue
        }
        Start-Sleep -Seconds 3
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
& ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "pkill -f '[a]uto_poweroff' || true" 2>$null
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
Log "=== ALL_CLOUD_WORK_AND_TEARDOWN_100_PERCENT_COMPLETE ==="
