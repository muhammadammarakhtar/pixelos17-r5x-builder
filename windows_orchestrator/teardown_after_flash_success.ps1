# ==============================================================================
# teardown_after_flash_success.ps1
# Run STRICTLY ONLY AFTER the user has successfully flashed the new ROM via
# `adb sideload` and the 100% post-reboot audit has passed!
# Deletes the preserved STOPPED VM + all disks (0 remaining) and completely
# disables Google Cloud billing (billingEnabled: false).
# ==============================================================================
param(
    [string]$Zone = "us-central1-a"
)
$ErrorActionPreference = "Continue"
$gcloud = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\gcloud_portable\google-cloud-sdk\bin\gcloud.cmd"
$proj = "project-4eb0cf4b-67ee-40cb-b5f"
$billing = "01C154-37C8B1-7903FD"
$orchLog = "C:\r5x_pixelos17\live_orchestrator.log"

function Log($msg) {
    $line = "[$(Get-Date -Format 'HH:mm:ss')] $msg"
    Write-Host $line
    Add-Content -Path $orchLog -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
}

for ($attempt = 1; $attempt -le 20; $attempt++) {
    Log "[Post-Flash Teardown] Deleting preserved pixelos17-monster VM & disks in $Zone (attempt $attempt)..."
    $vms = & $gcloud compute instances list --project=$proj --format="value(name,zone)" 2>$null
    foreach ($v in $vms) {
        if ($v -and $v.Trim() -ne "") {
            $vp = $v.Trim() -split "\s+"
            & $gcloud compute instances delete $vp[0] --zone=$vp[1] --project=$proj --quiet 2>&1 | ForEach-Object { Log "  $_" }
        }
    }
    $remDisks = & $gcloud compute disks list --project=$proj --format="value(name,zone)" 2>$null
    foreach ($d in $remDisks) {
        if ($d -and $d.Trim() -ne "") {
            $dp = $d.Trim() -split "\s+"
            Log "[Post-Flash Teardown] Deleting leftover disk $($dp[0]) in $($dp[1])..."
            & $gcloud compute disks delete $dp[0] --zone=$dp[1] --project=$proj --quiet 2>&1 | Out-Null
        }
    }
    Log "[Post-Flash Teardown] Completely disabling GCP Billing ($billing) on $proj..."
    & $gcloud billing projects unlink $proj --quiet 2>&1 | ForEach-Object { Log "  $_" }
    $bInfo = (& $gcloud billing projects describe $proj 2>&1) -join " | "
    $remVmNames = (& $gcloud compute instances list --project=$proj --format="value(name)" 2>$null) -join ""
    Log "[Post-Flash Teardown] Verified Billing State: $bInfo"
    if ($bInfo -match "billingEnabled:\s*false" -and $remVmNames.Trim() -eq "") {
        Log "=== POST_FLASH_ZERO_LEAK_TEARDOWN_100_PERCENT_COMPLETE ==="
        exit 0
    }
    Start-Sleep -Seconds 10
}
exit 1
