$ErrorActionPreference = "Continue"
$gcloud = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\gcloud_portable\google-cloud-sdk\bin\gcloud.cmd"
$proj = "project-4eb0cf4b-67ee-40cb-b5f"
$billing = "01C154-37C8B1-7903FD"
$destDir = "C:\r5x_pixelos17"
$orchLog = "$destDir\live_orchestrator.log"
$ipFile = "$destDir\current_vm_ip.txt"
$finFlag = "$destDir\build_finished.flag"
$key = "$HOME\.ssh\gcp_pixelos_ed25519"
$pubKeyFile = "$HOME\.ssh\gcp_pixelos_ed25519.pub"
$signingTar = "$destDir\private_signing_keys_DO_NOT_SHARE.tar.gz"
$buildSh = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\pixelos17-r5x-builder\05_gcp_autonomous_master_build.sh"
$sshOpts = @("-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null", "-o", "LogLevel=ERROR", "-o", "ConnectTimeout=15", "-i", $key)

Remove-Item -Force $ipFile, $finFlag, $orchLog -ErrorAction SilentlyContinue

function Log($msg) {
    $line = "[$(Get-Date -Format 'HH:mm:ss')] $msg"
    Write-Host $line
    Add-Content -Path $orchLog -Value $line -Encoding UTF8
}

function Safe-Teardown($activeZone) {
    Log "[Teardown] Deleting pixelos17-monster VM & disks in zone $activeZone..."
    if ($activeZone) {
        & $gcloud compute instances delete pixelos17-monster --zone=$activeZone --project=$proj --quiet 2>&1 | ForEach-Object { Log "  $_" }
    }
    $remDisks = & $gcloud compute disks list --project=$proj --format="value(name,zone)" 2>$null
    foreach ($d in $remDisks) {
        if ($d -and $d.Trim() -ne "") {
            $dp = $d.Trim() -split "\s+"
            Log "[Teardown] Deleting leftover disk $($dp[0]) in $($dp[1])..."
            & $gcloud compute disks delete $dp[0] --zone=$dp[1] --project=$proj --quiet 2>&1 | Out-Null
        }
    }
    Log "[Teardown] Unlinking GCP Billing Account ($billing) from $proj..."
    & $gcloud billing projects unlink $proj --quiet 2>&1 | ForEach-Object { Log "  $_" }
    $bInfo = (& $gcloud billing projects describe $proj 2>&1) -join " | "
    Log "[Teardown] Verified Billing State: $bInfo"
}

Log "=== Starting Autonomous PixelOS 17 (r5x) Clean GitHub Build Pipeline ==="
Log "Linking GCP Billing Account $billing to $proj..."
& $gcloud billing projects link $proj --billing-account=$billing --quiet 2>&1 | ForEach-Object { Log "  $_" }

Log "Waiting 20s for GCP billing & Compute Engine default network propagation..."
Start-Sleep -Seconds 20
for ($i = 0; $i -lt 24; $i++) {
    $net = & $gcloud compute networks describe default --project=$proj --format="value(name)" 2>$null
    if ($LASTEXITCODE -eq 0 -and $net -match "default") { break }
    Start-Sleep -Seconds 5
}

$pubKey = (Get-Content $pubKeyFile -Raw).Trim()
$zones = @("us-central1-a", "us-central1-b", "us-central1-c", "us-east1-b", "us-west1-b")
$activeZone = ""
$ip = ""

foreach ($z in $zones) {
    Log "Provisioning pixelos17-monster (12 vCPU, 96 GiB RAM, 250GB pd-ssd + 1000GB pd-standard srcdisk) in $z..."
    $createOut = & $gcloud compute instances create pixelos17-monster `
        --project=$proj `
        --zone=$z `
        --machine-type=n2-custom-12-98304 `
        --image-family=ubuntu-2404-lts-amd64 `
        --image-project=ubuntu-os-cloud `
        --boot-disk-size=250GB `
        --boot-disk-type=pd-ssd `
        --create-disk="name=pixelos17-srcdisk,size=1000GB,type=pd-standard,device-name=srcdisk,auto-delete=yes" `
        --metadata="ssh-keys=ammar_gcp_pixelos:$pubKey" 2>&1
    $createOut | ForEach-Object { Log "  $_" }
    if ($LASTEXITCODE -eq 0) {
        $activeZone = $z
        $ip = (& $gcloud compute instances describe pixelos17-monster --zone=$z --project=$proj --format="get(networkInterfaces[0].accessConfigs[0].natIP)").Trim()
        break
    }
    Log "Zone $z unavailable, trying next zone..."
}

if (-not $ip) {
    Log "[FATAL] Could not provision VM in any candidate zone!"
    Safe-Teardown $activeZone
    exit 1
}

Log "VM Created in $activeZone! External IP: $ip -- Waiting for SSH daemon..."
$sshReady = $false
for ($i = 0; $i -lt 30; $i++) {
    $ping = & ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "echo READY" 2>$null
    if ($LASTEXITCODE -eq 0 -and ($ping -join "") -match "READY") {
        $sshReady = $true
        break
    }
    Start-Sleep -Seconds 5
}

if (-not $sshReady) {
    Log "[FATAL] SSH did not come up on $ip!"
    Safe-Teardown $activeZone
    exit 1
}

Log "Uploading private RSA release-keys & 05_gcp_autonomous_master_build.sh..."
& scp.exe @sshOpts $signingTar "ammar_gcp_pixelos@${ip}:~/private_signing_keys_DO_NOT_SHARE.tar.gz"
& scp.exe @sshOpts $buildSh "ammar_gcp_pixelos@${ip}:~/05_gcp_autonomous_master_build.sh"
& ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "sed -i 's/\r$//' ~/05_gcp_autonomous_master_build.sh && chmod +x ~/05_gcp_autonomous_master_build.sh && tmux new-session -d -s pos17 'bash ~/05_gcp_autonomous_master_build.sh'"

Set-Content -Path $ipFile -Value $ip -NoNewline -Encoding Ascii
Log "Build tmux session 'pos17' LIVE on $ip! Monitoring until BUILD_COMPLETE_MARKER_SUCCESS..."

$sshFailCount = 0
while ($true) {
    $statusOut = & ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "if grep -q 'BUILD_COMPLETE_MARKER_SUCCESS' ~/pixelos17_build.log 2>/dev/null; then echo 'STATE:COMPLETE'; elif tmux has-session -t pos17 2>/dev/null; then echo 'STATE:RUNNING'; tail -n 1 ~/pixelos17_build.log 2>/dev/null; cat ~/credit_watchdog.status 2>/dev/null; else echo 'STATE:FAILED'; tail -n 100 ~/pixelos17_build.log 2>/dev/null; fi"
    if ($LASTEXITCODE -ne 0) {
        $sshFailCount++
        Log "[Monitor] Transient SSH check failure #$sshFailCount"
        if ($sshFailCount -ge 12) {
            Log "[FATAL] SSH failed 12 consecutive times! Tearing down safely..."
            Set-Content -Path $finFlag -Value "FAILED" -Encoding Ascii
            Safe-Teardown $activeZone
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
        Log "[FATAL] Build session exited without BUILD_COMPLETE_MARKER_SUCCESS! Last log lines:"
        $statusOut | ForEach-Object { Log "  $_" }
        Set-Content -Path $finFlag -Value "FAILED" -Encoding Ascii
        Safe-Teardown $activeZone
        exit 3
    }
    $progressLine = ($statusOut | Where-Object { $_ -notmatch "^STATE:" } | Select-Object -First 2) -join " | "
    Log $progressLine
    Start-Sleep -Seconds 60
}

Set-Content -Path $finFlag -Value "COMPLETE" -Encoding Ascii
$prodOut = "/mnt/srcdisk/pixelos17/out/target/product/r5x"
$finalWatchdog = (& ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "cat ~/credit_watchdog.status 2>/dev/null") -join " "
Log "[Download] Final Credit Watchdog: $finalWatchdog"

& scp.exe @sshOpts "ammar_gcp_pixelos@${ip}:${prodOut}/SHA256SUMS.txt" "$destDir\SHA256SUMS.txt"
if ($LASTEXITCODE -ne 0) {
    Log "[FATAL] Failed to fetch SHA256SUMS.txt!"
    Safe-Teardown $activeZone
    exit 4
}

$sumLines = Get-Content "$destDir\SHA256SUMS.txt" | Where-Object { $_.Trim() -ne "" }
foreach ($line in $sumLines) {
    $parts = $line.Trim() -split "\s+", 2
    $expectedHash = $parts[0].ToLower()
    $fileName = $parts[1].Trim()
    $localPath = Join-Path $destDir $fileName
    if (Test-Path $localPath) {
        Copy-Item -Force $localPath "$localPath.prev_bak" -ErrorAction SilentlyContinue
    }
    $remoteBytesRaw = (& ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "stat -c %s ${prodOut}/${fileName} 2>/dev/null").Trim()
    $remoteMB = if ($remoteBytesRaw -match "^\d+$") { [math]::Max(0.1, [math]::Round([double]$remoteBytesRaw / 1MB, 1)) } else { 100.0 }

    $verified = $false
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        Log "[Download] Downloading $fileName ($remoteMB MB, attempt $attempt)..."
        $scpJob = Start-Process -FilePath "scp.exe" -ArgumentList ($sshOpts + @("ammar_gcp_pixelos@${ip}:${prodOut}/${fileName}", $localPath)) -NoNewWindow -PassThru
        while (-not $scpJob.HasExited) {
            if (Test-Path $localPath) {
                $curMB = [math]::Round((Get-Item $localPath -ErrorAction SilentlyContinue).Length / 1MB, 1)
                $pct = [math]::Min(99.9, [math]::Round(($curMB / $remoteMB) * 100.0, 1))
                Log "  -> Progress: $curMB MB / $remoteMB MB ($pct%)"
            }
            Start-Sleep -Seconds 5
        }
        if ($scpJob.ExitCode -eq 0 -and (Test-Path $localPath)) {
            Log "[Verify] Computing SHA-256 of $fileName..."
            $actualHash = (Get-FileHash -Path $localPath -Algorithm SHA256).Hash.ToLower()
            if ($actualHash -eq $expectedHash) {
                Log "[Verify] 100% SHA-256 MATCH: $fileName = $actualHash"
                Remove-Item -Force "$localPath.prev_bak" -ErrorAction SilentlyContinue
                $verified = $true
                break
            } else {
                Log "[Verify] Hash mismatch for ${fileName}: expected $expectedHash, got $actualHash"
            }
        }
        Start-Sleep -Seconds 5
    }
    if (-not $verified) {
        Log "[FATAL] Could not verify $fileName after 3 download attempts!"
        Safe-Teardown $activeZone
        exit 5
    }
}

Safe-Teardown $activeZone

$newRom = ($sumLines | ForEach-Object { ($_ -split "\s+", 2)[1].Trim() } | Where-Object { $_ -like "PixelOS_r5x-17.0-*.zip" -and $_ -notlike "*Recovery-Sideload*" } | Select-Object -First 1)
foreach ($batName in @("FLASH_FIXED_PIXELOS17.bat", "UPGRADE_KEEP_DATA_PIXELOS17.bat")) {
    $batPath = Join-Path $destDir $batName
    if ($newRom -and (Test-Path $batPath)) {
        $bat = Get-Content $batPath -Raw
        $bat = [regex]::Replace($bat, 'PixelOS_r5x-17\.0-\d{8}-\d{4}\.zip', $newRom)
        Set-Content -Path $batPath -Value $bat -Encoding Ascii
        Log "[FlashScript] Updated $batName to $newRom"
    }
}

Log "=== ALL_CLOUD_WORK_AND_TEARDOWN_100_PERCENT_COMPLETE ==="
Log "Verified ROM ready at: $destDir\$newRom"
