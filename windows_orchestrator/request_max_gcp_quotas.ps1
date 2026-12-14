# ==============================================================================
# request_max_gcp_quotas.ps1
# Autonomously requests higher Compute Engine vCPU (32 -> 64) and SSD (1000 GB)
# quotas via Google Cloud's official Cloud Quotas API (cloudquotas.googleapis.com),
# prints exact live approval status, and unlinks billing (billingEnabled: false).
# ==============================================================================
param(
    [int]$TargetCpus = 32,
    [int]$TargetSsdGb = 1000,
    [string]$Region = "us-central1"
)
$ErrorActionPreference = "Continue"
$gcloud = "C:\Users\MUHAMMAD_AMMAR\.gemini\antigravity\scratch\gcloud_portable\google-cloud-sdk\bin\gcloud.cmd"
$proj = "project-4eb0cf4b-67ee-40cb-b5f"
$projNum = "410727558067"
$billing = "01C154-37C8B1-7903FD"
$email = "mdammarakhtar158@gmail.com"

Write-Host "[1/4] Temporarily linking billing ($billing) with 0 VMs/disks (INR 0.00 cost)..."
& $gcloud billing projects link $proj --billing-account=$billing --quiet | Out-Null
Start-Sleep -Seconds 4
& $gcloud services enable cloudquotas.googleapis.com --project=$proj --quiet | Out-Null

$token = (& $gcloud auth print-access-token).Trim()
$headers = @{
    "Authorization"       = "Bearer $token"
    "Content-Type"        = "application/json"
    "x-goog-user-project" = $proj
}

$prefsResp = Invoke-RestMethod -Method Get -Uri "https://cloudquotas.googleapis.com/v1/projects/$projNum/locations/global/quotaPreferences" -Headers $headers
$existing = @()
if ($prefsResp.quotaPreferences) { $existing = $prefsResp.quotaPreferences }

function Upsert-Quota($prefId, $quotaId, $val, $reg) {
    $reason = "Monthly Android AOSP/PixelOS open-source compilation burst workload (1-2 hours once per month; 0 persistent VMs)."
    $match = $existing | Where-Object {
        $_.quotaId -eq $quotaId -and (
            ((-not $reg) -and (-not $_.dimensions)) -or
            ($reg -and $_.dimensions -and $_.dimensions.region -eq $reg)
        )
    } | Select-Object -First 1

    $bodyObj = @{
        service       = "compute.googleapis.com"
        quotaId       = $quotaId
        quotaConfig   = @{ preferredValue = "$val" }
        justification = $reason
        contactEmail  = $email
    }
    if ($reg) { $bodyObj["dimensions"] = @{ region = $reg } }

    try {
        if ($match) {
            $bodyObj["name"] = $match.name
            $uri = "https://cloudquotas.googleapis.com/v1/$($match.name)?updateMask=quotaConfig.preferredValue,justification,contactEmail"
            Invoke-RestMethod -Method Patch -Uri $uri -Headers $headers -Body ($bodyObj | ConvertTo-Json -Depth 6) | Out-Null
            Start-Sleep -Seconds 3
            $chk = Invoke-RestMethod -Method Get -Uri "https://cloudquotas.googleapis.com/v1/$($match.name)" -Headers $headers
        } else {
            $uri = "https://cloudquotas.googleapis.com/v1/projects/$projNum/locations/global/quotaPreferences?quotaPreferenceId=$prefId"
            $res = Invoke-RestMethod -Method Post -Uri $uri -Headers $headers -Body ($bodyObj | ConvertTo-Json -Depth 6)
            Start-Sleep -Seconds 3
            $chk = Invoke-RestMethod -Method Get -Uri "https://cloudquotas.googleapis.com/v1/$($res.name)" -Headers $headers
        }
        Write-Host ("  [{0}] preferred={1} | granted={2} | reconciling={3} | detail={4}" -f $quotaId, $chk.quotaConfig.preferredValue, $chk.quotaConfig.grantedValue, $chk.reconciling, $chk.quotaConfig.stateDetail)
    } catch {
        Write-Host "  [$quotaId] Error: $($_.Exception.Message)"
    }
}

Write-Host "[2/4] Submitting autonomous Cloud Quotas API requests..."
Upsert-Quota "cpus-all-regions-auto" "CPUS-ALL-REGIONS-per-project" $TargetCpus ""
Upsert-Quota "cpus-region-auto" "CPUS-per-project-region" $TargetCpus $Region
Upsert-Quota "n2-cpus-region-auto" "N2-CPUS-per-project-region" $TargetCpus $Region
Upsert-Quota "c2d-cpus-region-auto" "C2D-CPUS-per-project-region" $TargetCpus $Region
Upsert-Quota "n2d-cpus-region-auto" "N2D-CPUS-per-project-region" $TargetCpus $Region
Upsert-Quota "c3-cpus-region-auto" "C3-CPUS-per-project-region" $TargetCpus $Region
Upsert-Quota "ssd-region-auto" "SSD-TOTAL-GB-per-project-region" $TargetSsdGb $Region

Write-Host "[3/4] Live effective quotas in $proj ($Region):"
& $gcloud compute project-info describe --project=$proj --format="json(quotas)" | ConvertFrom-Json | Select-Object -ExpandProperty quotas | Where-Object { $_.metric -eq "CPUS_ALL_REGIONS" } | Format-Table metric, limit, usage -AutoSize
& $gcloud compute regions describe $Region --project=$proj --format="json(quotas)" | ConvertFrom-Json | Select-Object -ExpandProperty quotas | Where-Object { $_.metric -match "^(CPUS|SSD_TOTAL_GB|LOCAL_SSD_TOTAL_GB|N2_CPUS|N2D_CPUS|C2D_CPUS|C3_CPUS)$" } | Format-Table metric, limit, usage -AutoSize

Write-Host "[4/4] Unlinking billing to keep zero active billing (billingEnabled: false)..."
& $gcloud billing projects unlink $proj --quiet | Out-Null
& $gcloud billing projects describe $proj
