$ErrorActionPreference = "SilentlyContinue"
$gcloud = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\gcloud_portable\google-cloud-sdk\bin\gcloud.cmd"
$proj = "project-4eb0cf4b-67ee-40cb-b5f"
$zone = "us-central1-a"
$ipFile = "C:\r5x_pixelos17\current_vm_ip.txt"
$finFlag = "C:\r5x_pixelos17\build_finished.flag"

if (Test-Path $finFlag) {
    $flagVal = (Get-Content $finFlag -Raw).Trim()
    if ($flagVal -eq "COMPLETE") {
        exit 10
    }
}

function Test-Tcp22([string]$targetIp) {
    if (-not $targetIp -or $targetIp -notmatch "^\d+\.\d+\.\d+\.\d+$") { return $false }
    $tcp = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $tcp.BeginConnect($targetIp, 22, $null, $null)
        if ($iar.AsyncWaitHandle.WaitOne(2500, $false) -and $tcp.Connected) {
            $tcp.EndConnect($iar) | Out-Null
            return $true
        }
    } catch {} finally {
        $tcp.Close()
    }
    return $false
}

if (Test-Path $ipFile) {
    $cachedIp = (Get-Content $ipFile -Raw).Trim()
    if (Test-Tcp22 $cachedIp) {
        exit 0
    }
}

try {
    $dns = [System.Net.Dns]::GetHostAddresses("compute.googleapis.com")
    if (-not $dns -or $dns.Count -eq 0) { throw "offline" }
} catch {
    Write-Host "[Local Network] PC Wi-Fi is offline or reconnecting; waiting 5s (zero SSH timeout)..." -ForegroundColor Yellow
    exit 20
}

$raw = (& $gcloud compute instances describe pixelos17-monster --zone=$zone --project=$proj --format="csv[no-heading](status,networkInterfaces[0].accessConfigs[0].natIP)" 2>$null | Select-Object -First 1)
if (-not $raw) {
    Write-Host "[Cloud Status] pixelos17-monster is not currently provisioned (INR 0/hr). Waiting..." -ForegroundColor Cyan
    exit 21
}

$parts = $raw.Trim() -split ","
$vmStatus = $parts[0].Trim()
$liveIp = if ($parts.Count -gt 1) { $parts[1].Trim() } else { "" }

if ($vmStatus -eq "RUNNING" -and $liveIp -match "^\d+\.\d+\.\d+\.\d+$") {
    Set-Content -Path $ipFile -Value $liveIp -NoNewline -Encoding Ascii
    if (Test-Tcp22 $liveIp) {
        Write-Host "[Auto-Synced IP] Connected to live RUNNING pixelos17-monster ($liveIp)!" -ForegroundColor Green
        exit 0
    } else {
        Write-Host "[Booting] pixelos17-monster ($liveIp) is RUNNING; waiting for SSH daemon (2-5s)..." -ForegroundColor Cyan
        exit 22
    }
}

if ($vmStatus -eq "STAGING" -or $vmStatus -eq "PROVISIONING") {
    Write-Host "[Booting] pixelos17-monster is starting ($vmStatus); live stream will attach automatically in a few seconds..." -ForegroundColor Cyan
    exit 22
}

if ($vmStatus -eq "TERMINATED" -or $vmStatus -eq "STOPPING" -or $vmStatus -eq "STOPPED") {
    $orchLog = "C:\r5x_pixelos17\live_orchestrator.log"
    $done = ((Test-Path $orchLog) -and (((Get-Content $orchLog -Tail 8) -join "`n") -match "ALL_CLOUD_WORK_AND_TEARDOWN_100_PERCENT_COMPLETE"))
    if (-not $done -and ($vmStatus -eq "TERMINATED" -or $vmStatus -eq "STOPPED")) {
        $active = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match "run_full_gcp_build_pipeline\.ps1|resume_monitor_and_teardown\.ps1" }
        if (-not $active -and (Test-Path "C:\r5x_pixelos17\resume_monitor_and_teardown.ps1")) {
            Write-Host "[Auto-Resume] Spawning resume_monitor_and_teardown.ps1 to wake VM & stream completed deliverables..." -ForegroundColor Green
            Start-Process -WindowStyle Hidden powershell.exe -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-File","C:\r5x_pixelos17\resume_monitor_and_teardown.ps1"
        }
    }
    Write-Host "[Cloud Auto-Saved] pixelos17-monster is $vmStatus (INR 0/hr compute cost -- 100% progress preserved on disk). Resuming VM / ROM download..." -ForegroundColor Yellow
    exit 23
}

Write-Host "[Cloud Status] pixelos17-monster state = $vmStatus ($liveIp). Rechecking..." -ForegroundColor Cyan
exit 24
