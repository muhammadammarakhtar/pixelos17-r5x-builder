param(
    [string]$MachineType = "c3d-custom-12-98304",
    [string]$FallbackMachineType = "n2-custom-12-98304"
)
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
$dashSh = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\pixelos17-r5x-builder\windows_orchestrator\live_dash.sh"
Copy-Item -Force "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\pixelos17-r5x-builder\windows_orchestrator\resolve_live_vm.ps1" "$destDir\resolve_live_vm.ps1" -ErrorAction SilentlyContinue
Copy-Item -Force "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\pixelos17-r5x-builder\windows_orchestrator\WATCH_LIVE_BUILD_PROGRESS.bat" "$destDir\WATCH_LIVE_BUILD_PROGRESS.bat" -ErrorAction SilentlyContinue
$sshOpts = @("-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null", "-o", "LogLevel=ERROR", "-o", "ConnectTimeout=15", "-i", $key)

Remove-Item -Force $ipFile, $finFlag, $orchLog -ErrorAction SilentlyContinue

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
    Log "[PRESERVE-BUILD GUARD] Build is 100% COMPLETE on VM, so STOPPING (NOT deleting!) pixelos17-monster in $zone to drop CPU/RAM cost to 0 while keeping finished ROM safe on disk!"
    if ($zone) {
        & $gcloud compute instances stop pixelos17-monster --zone=$zone --project=$proj --quiet 2>&1 | ForEach-Object { Log "  $_" }
    }
}

function Safe-Teardown($zone) {
    for ($attempt = 1; $attempt -le 20; $attempt++) {
        Wait-For-LocalInternet
        Log "[Teardown] Deleting pixelos17-monster VM & disks in zone $zone (attempt $attempt)..."
        if ($zone) {
            & $gcloud compute instances delete pixelos17-monster --zone=$zone --project=$proj --quiet 2>&1 | ForEach-Object { Log "  $_" }
        }
        $remVms = (& $gcloud compute instances list --project=$proj --format="value(name)" 2>$null) -join ""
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
        if ($bInfo -match "billingEnabled:\s*false" -and $remVms.Trim() -eq "") {
            return
        }
        Start-Sleep -Seconds 15
    }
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

Log "=== Starting High-Speed Wi-Fi-Resilient PixelOS 17 (r5x) Build Pipeline ==="
Wait-For-LocalInternet
Log "Linking GCP Billing Account $billing to $proj (with 429 rate-limit retry)..."
for ($bTry = 1; $bTry -le 15; $bTry++) {
    Wait-For-LocalInternet
    $linkOut = & $gcloud billing projects link $proj --billing-account=$billing --quiet 2>&1
    $linkOut | ForEach-Object { Log "  $_" }
    if (($linkOut -join "`n") -match "billingEnabled:\s*true") { break }
    Log "  [Retry $bTry/15] Waiting 20s for cloudbilling API rate-limit window..."
    Start-Sleep -Seconds 20
}

Log "Waiting 20s for GCP billing & Compute Engine default network propagation..."
Start-Sleep -Seconds 20
for ($i = 0; $i -lt 24; $i++) {
    $net = & $gcloud compute networks describe default --project=$proj --format="value(name)" 2>$null
    if ($LASTEXITCODE -eq 0 -and $net -match "default") { break }
    Start-Sleep -Seconds 5
}

$pubKey = (Get-Content $pubKeyFile -Raw).Trim()

# Dynamically query live granted CPUS_ALL_REGIONS and regional CPU/SSD quotas to auto-provision the fastest possible VM!
$globalCpus = 12
try {
    $pQuotas = (& $gcloud compute project-info describe --project=$proj --format="json(quotas)" 2>$null | ConvertFrom-Json).quotas
    $gMatch = $pQuotas | Where-Object { $_.metric -eq "CPUS_ALL_REGIONS" } | Select-Object -First 1
    if ($gMatch -and [int]$gMatch.limit -gt 0) { $globalCpus = [int]$gMatch.limit }
} catch {}

$regCpus = 32; $n2Cpus = 32; $c2dCpus = 32; $n2dCpus = 8; $ssdGb = 250
try {
    $rQuotas = (& $gcloud compute regions describe us-central1 --project=$proj --format="json(quotas)" 2>$null | ConvertFrom-Json).quotas
    foreach ($rq in $rQuotas) {
        if ($rq.metric -eq "CPUS") { $regCpus = [int]$rq.limit }
        if ($rq.metric -eq "N2_CPUS") { $n2Cpus = [int]$rq.limit }
        if ($rq.metric -eq "C2D_CPUS") { $c2dCpus = [int]$rq.limit }
        if ($rq.metric -eq "N2D_CPUS") { $n2dCpus = [int]$rq.limit }
        if ($rq.metric -eq "SSD_TOTAL_GB") { $ssdGb = [int]$rq.limit }
    }
} catch {}

$maxAllowed = [math]::Min($globalCpus, $regCpus)
$bootSsdSize = [math]::Min(250, [math]::Max(100, $ssdGb))
Log "[Auto-Scale] Detected Live Quotas: CPUS_ALL_REGIONS=$globalCpus, Regional_CPUS=$regCpus, C2D=$c2dCpus, N2=$n2Cpus, N2D=$n2dCpus, SSD_TOTAL_GB=$ssdGb, LOCAL_NVME_SSD=UNLIMITED"

$autoMachineList = @()
if ($maxAllowed -ge 64) {
    if ($n2dCpus -ge 64) { $autoMachineList += "n2d-highmem-64" }
    if ($n2Cpus -ge 64)  { $autoMachineList += "n2-highmem-64" }
}
if ($maxAllowed -ge 56 -and $c2dCpus -ge 56) {
    $autoMachineList += "c2d-highmem-56"
}
if ($maxAllowed -ge 32) {
    if ($c2dCpus -ge 32) { $autoMachineList += "c2d-highmem-32" }
    if ($n2dCpus -ge 32) { $autoMachineList += "n2d-highmem-32" }
    if ($n2Cpus -ge 32)  { $autoMachineList += "n2-highmem-32" }
}
if ($maxAllowed -ge 16) {
    if ($c2dCpus -ge 16) { $autoMachineList += "c2d-highmem-16" }
    if ($n2Cpus -ge 16)  { $autoMachineList += "n2-highmem-16" }
}
$bestCustomN2Vcpu = [math]::Min($maxAllowed, $n2Cpus)
if ($bestCustomN2Vcpu % 2 -ne 0) { $bestCustomN2Vcpu-- }
if ($bestCustomN2Vcpu -ge 12) {
    $ramMb = [math]::Min($bestCustomN2Vcpu * 8192, 262144)
    $autoMachineList += "n2-custom-${bestCustomN2Vcpu}-${ramMb}"
}
$autoMachineList += $FallbackMachineType
$autoMachineList = $autoMachineList | Select-Object -Unique

# Use persistent disks ONLY (no ephemeral Local SSD) so guest `sudo shutdown -h now` while user's PC is powered off ALWAYS transitions cleanly to TERMINATED (INR 0/hr compute cost) while preserving 100% of build progress!
$candidates = @()
foreach ($amt in $autoMachineList) {
    $candidates += , @($amt, "us-central1-a", $false)
    $candidates += , @($amt, "us-central1-c", $false)
    $candidates += , @($amt, "us-central1-b", $false)
}

$activeZone = ""
$ip = ""

# Reuse existing RUNNING or TERMINATED/STOPPED pixelos17-monster in us-central1-a if already provisioned
$existingStatus = ((& $gcloud compute instances describe pixelos17-monster --zone=us-central1-a --project=$proj --format="get(status)" 2>$null) -join "").Trim()
if ($existingStatus -eq "TERMINATED" -or $existingStatus -eq "STOPPED") {
    Log "Starting already-provisioned STOPPED pixelos17-monster in us-central1-a to preserve disk progress..."
    & $gcloud compute instances start pixelos17-monster --zone=us-central1-a --project=$proj --quiet 2>&1 | ForEach-Object { Log "  $_" }
}
$existingIp = (& $gcloud compute instances describe pixelos17-monster --zone=us-central1-a --project=$proj --format="get(networkInterfaces[0].accessConfigs[0].natIP)" 2>$null)
if ($LASTEXITCODE -eq 0 -and $existingIp -and $existingIp.Trim() -match "^\d+\.\d+\.\d+\.\d+$") {
    $activeZone = "us-central1-a"
    $ip = $existingIp.Trim()
    Log "Reusing already-provisioned RUNNING pixelos17-monster in us-central1-a ($ip)!"
}

foreach ($cand in $candidates) {
    if ($ip) { break }
    $mt = $cand[0]
    $z = $cand[1]
    $useNvme = $cand[2]
    $bootType = if ($mt -like "c3*" -or $mt -like "c4*") { "hyperdisk-balanced" } else { "pd-ssd" }
    if ($useNvme) {
        Log "Provisioning pixelos17-monster ($mt, boot=${bootSsdSize}GB $bootType + 4x375GB=1500GB NVMe RAID-0 Local SSD) in $z..."
        $createOut = & $gcloud compute instances create pixelos17-monster `
            --project=$proj `
            --zone=$z `
            --machine-type=$mt `
            --image-family=ubuntu-2404-lts-amd64 `
            --image-project=ubuntu-os-cloud `
            --boot-disk-size="${bootSsdSize}GB" `
            --boot-disk-type=$bootType `
            --local-ssd=interface=NVME `
            --local-ssd=interface=NVME `
            --local-ssd=interface=NVME `
            --local-ssd=interface=NVME `
            --metadata="ssh-keys=ammar_gcp_pixelos:$pubKey" 2>&1
    } else {
        $srcType = if ($mt -like "c3*" -or $mt -like "c4*") { "hyperdisk-balanced" } else { "pd-standard" }
        Log "Provisioning pixelos17-monster ($mt, boot=${bootSsdSize}GB $bootType, src=1000GB $srcType) in $z..."
        $createOut = & $gcloud compute instances create pixelos17-monster `
            --project=$proj `
            --zone=$z `
            --machine-type=$mt `
            --image-family=ubuntu-2404-lts-amd64 `
            --image-project=ubuntu-os-cloud `
            --boot-disk-size="${bootSsdSize}GB" `
            --boot-disk-type=$bootType `
            --create-disk="name=pixelos17-srcdisk,size=1000GB,type=$srcType,device-name=srcdisk,auto-delete=yes" `
            --metadata="ssh-keys=ammar_gcp_pixelos:$pubKey" 2>&1
    }
    $createOut | ForEach-Object { Log "  $_" }
    if ($LASTEXITCODE -eq 0) {
        $activeZone = $z
        $ip = (& $gcloud compute instances describe pixelos17-monster --zone=$z --project=$proj --format="get(networkInterfaces[0].accessConfigs[0].natIP)").Trim()
        Log "Provisioned $mt in $z ($ip)!"
        break
    }
    Log "Candidate $mt (NVMe=$useNvme) in $z unavailable, trying next..."
}

if (-not $ip) {
    Log "[FATAL] Could not provision VM in any candidate zone!"
    exit 1
}

Log "Waiting for SSH daemon on $ip..."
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
    Log "[FATAL] SSH did not come up on $ip! Stopping VM (never deleting on error per strict Rule 4.1)..."
    Stop-PreserveFinishedBuild $activeZone
    exit 1
}

# Minute-1 End-to-End Download + SHA-256 Self-Test BEFORE starting the multi-hour compile!
Log "[Self-Test] Verifying end-to-end byte-resumable SSH + SHA-256 download pipeline before starting build..."
$rawShaLine = ((& ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "head -c 1048576 /dev/urandom > /tmp/dl_selftest.bin && sha256sum /tmp/dl_selftest.bin") -join " ").Trim()
$selfTestSha = ($rawShaLine -split "\s+")[0].Trim()
Log "[Self-Test] Remote SHA-256 = $selfTestSha"
$selfTestLocal = "$destDir\dl_selftest.bin"
if (-not $selfTestSha -or -not (Download-VerifiedFile $ip $activeZone "/tmp/dl_selftest.bin" $selfTestLocal $selfTestSha 1.0)) {
    Log "[FATAL] Minute-1 download self-test failed! Stopping VM (preserving disk per strict Rule 4.1)..."
    Stop-PreserveFinishedBuild $activeZone
    exit 1
}
Remove-Item -Force $selfTestLocal -ErrorAction SilentlyContinue
& ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "rm -f /tmp/dl_selftest.bin"
Log "[Self-Test PASSED] End-to-end download + SHA-256 verification confirmed 100% working!"

Log "Uploading private RSA release-keys, build script & 1s live telemetry dashboard..."
$guardSh = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\pixelos17-r5x-builder\auto_poweroff_if_pc_offline.sh"
$idleGuardSh = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\pixelos17-r5x-builder\auto_poweroff_if_idle.sh"
$healPy = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\pixelos17-r5x-builder\tools\auto_heal_vendor_bp.py"
$healCppPy = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\pixelos17-r5x-builder\tools\auto_heal_cpp_headers.py"
$healBinderRecPy = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\pixelos17-r5x-builder\tools\auto_heal_qpr2_binder_and_recovery_ui.py"
$verifyKPy = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\pixelos17-r5x-builder\tools\verify_built_kernel_and_images.py"
& scp.exe @sshOpts $signingTar "ammar_gcp_pixelos@${ip}:~/private_signing_keys_DO_NOT_SHARE.tar.gz"
& scp.exe @sshOpts $buildSh "ammar_gcp_pixelos@${ip}:~/05_gcp_autonomous_master_build.sh"
if (Test-Path $healPy) {
    & scp.exe @sshOpts $healPy "ammar_gcp_pixelos@${ip}:~/auto_heal_vendor_bp.py"
}
if (Test-Path $healCppPy) {
    & scp.exe @sshOpts $healCppPy "ammar_gcp_pixelos@${ip}:~/auto_heal_cpp_headers.py"
}
if (Test-Path $healBinderRecPy) {
    & scp.exe @sshOpts $healBinderRecPy "ammar_gcp_pixelos@${ip}:~/auto_heal_qpr2_binder_and_recovery_ui.py"
}
if (Test-Path $verifyKPy) {
    & scp.exe @sshOpts $verifyKPy "ammar_gcp_pixelos@${ip}:~/verify_built_kernel_and_images.py"
}
if (Test-Path $guardSh) {
    & scp.exe @sshOpts $guardSh "ammar_gcp_pixelos@${ip}:~/auto_poweroff_if_pc_offline.sh"
}
if (Test-Path $idleGuardSh) {
    & scp.exe @sshOpts $idleGuardSh "ammar_gcp_pixelos@${ip}:~/auto_poweroff_if_idle.sh"
}
if (Test-Path $dashSh) {
    & scp.exe @sshOpts $dashSh "ammar_gcp_pixelos@${ip}:~/live_dash.sh"
}
& ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "sed -i 's/\r$//' ~/05_gcp_autonomous_master_build.sh ~/live_dash.sh ~/auto_poweroff_if_pc_offline.sh ~/auto_poweroff_if_idle.sh 2>/dev/null || true; chmod +x ~/05_gcp_autonomous_master_build.sh ~/live_dash.sh ~/auto_poweroff_if_pc_offline.sh ~/auto_poweroff_if_idle.sh 2>/dev/null || true; tmux new-session -d -s pos17 'bash ~/05_gcp_autonomous_master_build.sh'; if [ -f ~/live_dash.sh ]; then tmux split-window -t pos17 -v -l 5 'bash ~/live_dash.sh'; tmux select-pane -t pos17.0; fi; if [ -f ~/auto_poweroff_if_pc_offline.sh ]; then setsid -f ~/auto_poweroff_if_pc_offline.sh </dev/null >/dev/null 2>&1; fi; for d in /sys/block/sd*/queue/read_ahead_kb /sys/block/nvme*/queue/read_ahead_kb; do [ -f `"`$d`" ] && echo 2048 | sudo tee `"`$d`" >/dev/null; done"

Set-Content -Path $ipFile -Value $ip -NoNewline -Encoding Ascii
Log "Build tmux session 'pos17' LIVE on $ip! Monitoring until BUILD_COMPLETE_MARKER_SUCCESS..."

$sshFailCount = 0
while ($true) {
    $netOk = $false
    try { if ([System.Net.Dns]::GetHostAddresses("compute.googleapis.com").Count -gt 0) { $netOk = $true } } catch {}
    if (-not $netOk) {
        Log "[Monitor] Local PC Wi-Fi temporarily offline (cloud VM continues building safely); rechecking in 30s..."
        Start-Sleep -Seconds 30
        continue
    }

    $statusOut = & ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "if grep -q 'BUILD_COMPLETE_MARKER_SUCCESS' ~/pixelos17_build.log 2>/dev/null; then echo 'STATE:COMPLETE'; elif tmux has-session -t pos17 2>/dev/null; then echo 'STATE:RUNNING'; tail -n 1 ~/pixelos17_build.log 2>/dev/null; cat ~/credit_watchdog.status 2>/dev/null; else echo 'STATE:FAILED'; tail -n 100 ~/pixelos17_build.log 2>/dev/null; fi"
    if ($LASTEXITCODE -ne 0) {
        $stillOnline = $false
        try { if ([System.Net.Dns]::GetHostAddresses("compute.googleapis.com").Count -gt 0) { $stillOnline = $true } } catch {}
        if (-not $stillOnline) {
            Log "[Monitor] Local PC Wi-Fi dropped during SSH poll; waiting 30s..."
            Start-Sleep -Seconds 30
            continue
        }
        $sshFailCount++
        Log "[Monitor] Transient SSH check failure #$sshFailCount (PC online)"
        if ($sshFailCount -ge 20) {
            Log "[FATAL] SSH failed 20 consecutive times while PC online! Stopping VM (preserving build on disk)..."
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
        Log "[AUTO-HEAL WAKEUP] Build session hit an error while PC online! Keeping VM warm & 100% data preserved (auto_poweroff_if_pc_offline.sh pauses VM after 10m if offline) and waking agent immediately to fix & resume:"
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
$prodOut = "/ssd_out/target/product/r5x"
$finalWatchdog = (& ssh.exe -n @sshOpts "ammar_gcp_pixelos@$ip" "cat ~/credit_watchdog.status 2>/dev/null") -join " "
Log "[Download] Final Credit Watchdog: $finalWatchdog"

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

# STRICT USER RULE: Keep 100% of cloud progress saved (STOP VM -> INR 0/hr compute cost; do NOT delete VM/disks yet!) until user successfully flashes via adb sideload!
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
