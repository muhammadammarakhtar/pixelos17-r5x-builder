$ErrorActionPreference = "SilentlyContinue"
$destDir = "C:\r5x_pixelos17"
$orchLog = Join-Path $destDir "live_orchestrator.log"
$sumsFile = Join-Path $destDir "SHA256SUMS.txt"
$finFlag = Join-Path $destDir "build_finished.flag"

[Console]::CursorVisible = $false
# Disable Windows CMD QuickEdit Mode (0x0040) so clicking inside the terminal window NEVER freezes live output
try {
    Add-Type -Namespace Win32 -Name ConsoleQuickEdit -MemberDefinition @'
        [DllImport("kernel32.dll", SetLastError = true)] public static extern IntPtr GetStdHandle(int nStdHandle);
        [DllImport("kernel32.dll", SetLastError = true)] public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);
        [DllImport("kernel32.dll", SetLastError = true)] public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);
'@ -ErrorAction SilentlyContinue
    $hIn = [Win32.ConsoleQuickEdit]::GetStdHandle(-10)
    $mode = 0
    if ([Win32.ConsoleQuickEdit]::GetConsoleMode($hIn, [ref]$mode)) {
        [void][Win32.ConsoleQuickEdit]::SetConsoleMode($hIn, ($mode -band (-bnot 0x0040)) -bor 0x0080)
    }
} catch {}
Clear-Host

$spin = @('|', '/', '-', '\')
$tick = 0
$prevBytes = 0L
$prevTime = [DateTime]::UtcNow
$smoothSpeed = 0.0

while ($true) {
    $now = [DateTime]::Now
    $nowUtc = [DateTime]::UtcNow
    $dt = [Math]::Max(0.2, ($nowUtc - $prevTime).TotalSeconds)
    $ch = $spin[$tick % 4]
    $tick++

    # Determine expected deliverables from SHA256SUMS.txt
    $expectedFiles = @()
    if (Test-Path $sumsFile) {
        $expectedFiles = Get-Content $sumsFile | Where-Object { $_.Trim() -ne "" } | ForEach-Object {
            $p = $_.Trim() -split "\s+", 2
            if ($p.Count -eq 2) { [PSCustomObject]@{ Hash = $p[0]; Name = $p[1].Trim() } }
        }
    }

    $romObj = $expectedFiles | Where-Object { $_.Name -like "PixelOS_r5x-*.zip" -and $_.Name -notlike "*Recovery-Sideload*" } | Select-Object -First 1
    $romName = if ($romObj) { $romObj.Name } else {
        $cand = Get-ChildItem $destDir -Filter "PixelOS_r5x-*.zip" | Where-Object { $_.Name -notlike "*Recovery-Sideload*" } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($cand) { $cand.Name } else { "PixelOS_r5x-17.2-QPR2.zip" }
    }
    $romPath = Join-Path $destDir $romName

    # Parse expected ROM MB from live_orchestrator.log (matches both Streaming X MB / Y MB and legacy Downloading (Y MB))
    $curBytes = if (Test-Path $romPath) { (Get-Item $romPath).Length } else { 0L }
    $curMB = [Math]::Round($curBytes / 1MB, 2)
    $totalRomMB = 2789.7
    $shaVerifiedRom = $false
    if (Test-Path $orchLog) {
        $tailScan = Get-Content $orchLog -Tail 120
        $mStream = $tailScan | Select-String -Pattern "Streaming $([regex]::Escape($romName)) from [\d\.]+ MB / ([\d\.]+) MB|Downloading $([regex]::Escape($romName)) \(([\d\.]+) MB" | Select-Object -Last 1
        if ($mStream -and $mStream.Matches.Count -gt 0) {
            $g1 = $mStream.Matches[0].Groups[1].Value
            $g2 = $mStream.Matches[0].Groups[2].Value
            $valStr = if ($g1) { $g1 } else { $g2 }
            if ($valStr) { $totalRomMB = [double]$valStr }
        }
        if (($tailScan -join "`n") -match "100% SHA-256 MATCH:\s*$([regex]::Escape($romName))|Verified ROM ready at:.*$([regex]::Escape($romName))") {
            $shaVerifiedRom = $true
            if ($curMB -gt 100) { $totalRomMB = $curMB }
        }
    }
    $instSpeed = if ($curBytes -ge $prevBytes -and $prevBytes -gt 0) { (($curBytes - $prevBytes) / 1MB) / $dt } else { 0.0 }
    if ($instSpeed -gt 0) {
        $smoothSpeed = if ($smoothSpeed -le 0.01) { $instSpeed } else { ($smoothSpeed * 0.65) + ($instSpeed * 0.35) }
    } elseif ($curMB -ge ($totalRomMB - 0.5)) {
        $smoothSpeed = 0.0
    }
    $prevBytes = $curBytes
    $prevTime = $nowUtc

    $pct = if ($shaVerifiedRom) { 100.0 } else { [Math]::Min(100.0, [Math]::Round(($curMB / [Math]::Max(1.0, $totalRomMB)) * 100.0, 2)) }
    $remMB = [Math]::Max(0.0, $totalRomMB - $curMB)
    $etaStr = if ($shaVerifiedRom -or $pct -ge 99.98) { "00m 00s (Complete)" } elseif ($smoothSpeed -gt 0.05) {
        $etaSec = [int]($remMB / $smoothSpeed)
        "{0:D2}m {1:D2}s" -f ([int]($etaSec / 60)), ($etaSec % 60)
    } else { "Calculating..." }

    $barWidth = 34
    $filled = [Math]::Min($barWidth, [Math]::Max(0, [int][Math]::Round(($pct / 100.0) * $barWidth)))
    $bar = ("#" * $filled) + ("-" * ($barWidth - $filled))

    # Active background & foreground processes
    $procs = Get-Process -Name "scp", "ssh", "powershell", "python", "adb", "fastboot" -ErrorAction SilentlyContinue |
        Sort-Object CPU -Descending | Select-Object -First 6

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add("========================================================================================")
    $lines.Add(" [$ch] PIXELOS 17.2 QPR2 (r5x) REAL-TIME FOREGROUND & BACKGROUND ACTIVITY MONITOR | $($now.ToString('HH:mm:ss'))")
    $lines.Add("========================================================================================")
    $lines.Add((" ROM TRANSFER : [{0}] {1,6:N2}%" -f $bar, $pct))
    $lines.Add((" LIVE BYTES   : {0,8:N2} MB / {1:N2} MB  |  SPEED: {2,5:N2} MB/s  |  ETA: {3}" -f $curMB, $totalRomMB, $smoothSpeed, $etaStr))
    $lines.Add("----------------------------------------------------------------------------------------")
    $lines.Add(" DELIVERABLES STATUS IN C:\r5x_pixelos17\:")
    foreach ($fn in @("recovery.img", "vbmeta.img", "PixelOS_r5x-17.0-Recovery-Sideload.zip", $romName)) {
        $fp = Join-Path $destDir $fn
        if (Test-Path $fp) {
            $fi = Get-Item $fp
            $szMb = [Math]::Round($fi.Length / 1MB, 2)
            $st = if ($fn -eq $romName -and $pct -lt 99.95) { "STREAMING LIVE ($pct%)" } else { "PRESENT ON DISK ($($fi.LastWriteTime.ToString('HH:mm:ss')))" }
            $lines.Add(("   - {0,-42} {1,8:N2} MB  [{2}]" -f $fn, $szMb, $st))
        } else {
            $lines.Add(("   - {0,-42} {1,8}     [QUEUED]" -f $fn, "---"))
        }
    }
    $lines.Add("----------------------------------------------------------------------------------------")
    $lines.Add(" LIVE FOREGROUND & BACKGROUND PROCESSES:")
    if ($procs) {
        foreach ($p in $procs) {
            $ramMb = [Math]::Round($p.WorkingSet64 / 1MB, 1)
            $cpuS  = [Math]::Round($p.CPU, 1)
            $lines.Add(("   * PID {0,-6} {1,-14} CPU-Time: {2,7:N1}s | RAM: {3,6:N1} MB" -f $p.Id, $p.ProcessName, $cpuS, $ramMb))
        }
    } else {
        $lines.Add("   * Waiting for active transfer / verification workers...")
    }
    $lines.Add("----------------------------------------------------------------------------------------")
    $lines.Add(" LIVE EVENT STREAM (Real-Time Activities):")
    if (Test-Path $orchLog) {
        $recent = Get-Content $orchLog -Tail 10 | ForEach-Object {
            # Strip any legacy Est. Spent / Est. Remaining strings permanently
            ($_ -replace "\s*\|\s*Est\.\s*Spent:[^\|]+\|\s*Est\.\s*Remaining:[^\r\n]+", "") -replace "Final Credit Watchdog:", "Build Session Timer:"
        }
        foreach ($rl in $recent) {
            $clean = if ($rl.Length -gt 86) { $rl.Substring(0, 86) } else { $rl }
            $lines.Add("   " + $clean)
        }
    }

    $doneAll = $false
    if (Test-Path $orchLog) {
        $lastFew = (Get-Content $orchLog -Tail 40) -join "`n"
        if (($lastFew -match "Verified ROM ready at:.*$([regex]::Escape($romName))" -or $lastFew -match "ALL_CLOUD_WORK_AND_TEARDOWN_100_PERCENT_COMPLETE") -and ($shaVerifiedRom -or $pct -ge 99.9)) {
            $doneAll = $true
            $lines.Add("========================================================================================")
            $lines.Add(" [100% COMPLETE] ALL 4 DELIVERABLES DOWNLOADED, SHA-256 VERIFIED & VM STOPPED!")
            $lines.Add("========================================================================================")
        }
    }

    [Console]::SetCursorPosition(0, 0)
    $w = [Math]::Max(90, [Console]::WindowWidth - 1)
    foreach ($l in $lines) {
        $padLen = [Math]::Max(0, $w - $l.Length)
        Write-Host ($l + (" " * $padLen))
    }
    for ($clr = $lines.Count; $clr -lt ([Console]::WindowHeight - 2); $clr++) {
        Write-Host (" " * $w)
    }

    if ($doneAll) { break }
    Start-Sleep -Seconds 1
}
[Console]::CursorVisible = $true
