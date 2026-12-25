# Mandatory Engineering & Single Permanent Vision for PixelOS (`r5x` / Realme 5s `RMX1925`)

**SINGLE PERMANENT VISION (FROM NOW TILL ETERNITY):**
Every single build MUST deliver an experience comparable to the **latest flagship Google Pixel of the current time**:
- **Absolute Latest Major Android OS & QPR Release**
- **Absolute Latest Monthly Security Patch (`RELEASE_PLATFORM_SECURITY_PATCH`)**
- **Absolute Latest Google Play System Update (Mainline APEX modules), Google Play Store, Google Play Services, Pixel Launcher, Android System Intelligence, and all Google Pixel flagship features/allies**
- **100% Synced from BOTH Official `PixelOS-AOSP` / `PixelOS-Devices` AND Official/Upstream Realme `r5x` (`RMX1925`) GitHub** into `github.com/muhammadammarakhtar/*` BEFORE every build, while preserving verified `r5x` stability fixes so the OS runs 100% rock-solid.

Whenever building or updating **Realme 5s (`RMX1925` / unified codename `r5x`, Qualcomm `SM6125` / `trinket`)**, **ALWAYS** execute this exact chronological pipeline without exception:

## Phase 1 — Extract & Sync Everything Latest From Official PixelOS (`PixelOS-AOSP` & `PixelOS-Devices` & Pixel GMS) First
1. Inspect `https://github.com/PixelOS-AOSP`, `https://github.com/PixelOS-Devices`, and `vendor/pixel/gms` (`PixelOS-AOSP/proprietary_vendor_pixel_gms-*`):
   - Fetch the absolute latest branch/tag, `android_manifest` (`default.xml` + `snippets/pixelos.xml` + `snippets/lineage.xml`), `android_vendor_lineage` (`RELEASE_PLATFORM_SECURITY_PATCH`, `aconfig` release flag values, build/soong rules), `vendor_custom`, and `proprietary_vendor_pixel_gms` (latest Google Play System Update Mainline APEXes, Google Play Store, Google Play Services, and Pixel flagship apps).
   - Review what official PixelOS maintainers changed across officially supported Qualcomm devices (new HAL interfaces, VINTF entries, SEPolicy rules, APEX/system properties, overlay migrations, deprecation removals) so `r5x` receives 100% of official PixelOS features, security patches, Google Play System Updates, and platform fixes.
2. Merge/rebase the upstream `PixelOS-AOSP` updates into `muhammadammarakhtar/android_manifest` and `muhammadammarakhtar/android_vendor_lineage`, preserving required Realme 5s (`r5x` / Linux `4.14`) overrides (`native_app_zygote=DISABLED`, `native_framework_prototype=DISABLED`, PCC `UID 30119` flags `DISABLED`, etc.) unless proven resolved live on hardware.

## Phase 2 — Audit & Fork All Upstream Realme `r5x` / `RMX1925` Modules & Dependencies
1. Search and audit all official Realme `r5x` / `trinket` / `SM6125` upstream sources across GitHub (including `realme-trinket-devs`, `PixelOS-Devices`, `LineageOS` `sm6125`/`trinket`/`qcom` hardware repos, and active `r5x`/`RMX1925` maintainers):
   - Identify **every** new commit, Realme 5s (`RMX1925`)-specific config/audio/camera/sensor/NFC/biometric change, proprietary blob update, kernel patch (`4.14` / BPF / scheduler / binder / memory), SEPolicy addition, or newly split external module/repository dependency (`hardware/*`, `vendor/*`, `packages/resources/devicesettings`, etc.).
2. If upstream introduces any new repository, HAL module, or dependency required for `r5x` / `RMX1925`:
   - **Fork or create that repository directly under `https://github.com/muhammadammarakhtar/*`** first.
   - Register it in `muhammadammarakhtar/local_manifest` (`r5x.xml`) and/or `muhammadammarakhtar/android_manifest`.
3. Sync and integrate all upstream device, vendor, and kernel changes into:
   - `muhammadammarakhtar/android_device_realme_r5x`
   - `muhammadammarakhtar/vendor_realme_r5x`
   - `muhammadammarakhtar/kernel_realme_sm6125` (pinned to proven booting `204bb51dd76f` baseline)
   while preserving all verified `r5x` fixes (`aidl/fingerprint` V4 `hat.version = 0` + `mSyncCv` TrustZone `onSyncTemplates` barrier + `r5x_fids` persistence + `rem=9999` drop + `1001`/`1002` mapping + `createSession()` safe close, vendor `0x01ad94` `NOP` TrustZone `do_enumerate` boot fix, `custom_r5x.mk`, `BOARD_EXT4_SHARE_DUP_BLOCKS := true`, `lahaina` Adreno + `displayservice@1.0`, `qpnp-qg` battery SOC fix, and Android 17 BPF/UFFD configs).
   - **CRITICAL KERNEL BOOTABILITY GUARDRAIL (NEVER VIOLATE):**
     1) **NEVER** drop `CONFIG_CRYPTO_SHA1=y` from `arch/arm64/configs/r5x_defconfig` (upstream `da267dd3f8ac` dropped it, breaking Android `netd` XFRM `hmac(sha1)` / `fscrypt` and triggering `reboot,bootloader` at `T+12s`).
     2) **NEVER** merge partial `clone3()` backports into Linux `4.14` unless full Linux `5.7` `CLONE_INTO_CGROUP` (`0x200000000ULL`) + cgroup v2 `clone_args` support is also backported and live-tested via `fastboot flash boot` first (wiring `__NR_clone3` without `CLONE_INTO_CGROUP` makes `clone3()` return `-EINVAL` instead of `-ENOSYS`, crashing Android 17+ `init` / `libprocessgroup` into `bootloader` at `T+12s`). `05_gcp_autonomous_master_build.sh` enforces both checks automatically as a hard pre-build gate.

## Phase 3 — Live ADB Test First & Save 100% Permanently to GitHub BEFORE Building
1. **Live ADB Pre-Test:** Whenever a fix, property, script, overlay, or binary behavior can be tested live via `C:\r5x_pixelos17\platform-tools\adb.exe` on the connected Realme 5s (`serial: 180fe330`), test and confirm it passes live on the device **first**.
2. **GitHub First (Zero Unpushed Builds):** Commit (strictly LF `\n` line endings) and push **every single synced upstream update, newly forked dependency, manifest change, and fix** permanently to `https://github.com/muhammadammarakhtar/*` **before** launching any ROM or kernel build.
3. Keep `muhammadammarakhtar/r5x-private-signing-keys` strictly **private** and sign every build with the exact same RSA `release-keys` so seamless OTA upgrades work without data wipe.

## Phase 4 — One-Word `"BUILD"` Trigger, PC-Off Persistent Cloud Auto-Stop & Pre-Flash Preservation
1. **One-Word `"BUILD"` Command & Persistent Maximum VM Configuration (STRICT):**
   - Upon receiving **`BUILD`**, after completing Phases 1–3, link GCP billing and provision the highest allowed persistent-disk VM (`n2-custom-12-98304` or highest granted vCPU/RAM with `250 GB pd-ssd` `/ssd_out` bind-mounted onto `out` + `1000 GB` persistent `srcdisk`; **do NOT attach ephemeral `--local-ssd`** so guest `sudo shutdown -h now` always transitions cleanly to `TERMINATED` at `INR 0/hr` compute cost while preserving 100% of progress across PC shutdowns!), apply all maximum Linux kernel/memory/I/O/scheduler tunings, pass the Minute-1 `.NET SHA256` download self-test, and deploy `auto_poweroff_if_pc_offline.sh`.
   - **Live Observation Until Compilation Starts + Return-Time Handover (STRICT):**
     1) Immediately give the user `C:\r5x_pixelos17\WATCH_LIVE_BUILD_PROGRESS.bat` so they can watch live stats (`repo sync` → Stage 4 gates → Stage 5 `breakfast` & compilation startup) in real time, while building continuously without interruption.
     2) The user keeps their PC ON **until actual Stage 5 compilation starts**, then asks for the return time and turns off their PC; provide the **exact expected return time (`IST`) for 100% build completion** so the user can turn off their PC while the cloud VM finishes compiling and auto-powers off (`TERMINATED` / `STOPPED` = `INR 0/hr` CPU/RAM cost) with 100% of progress saved on persistent disk.
2. **Download & Keep Progress Saved (`STOP` VM — NEVER Delete Before Successful `adb sideload` Flash!):**
   - When the user returns, start the stopped VM, download & `.NET SHA256`-verify `recovery.img`, `vbmeta.img`, `PixelOS_r5x-17.0-Recovery-Sideload.zip`, and the signed OTA ROM `.zip` into `C:\r5x_pixelos17\`, and **IMMEDIATELY `STOP` (`gcloud compute instances stop`, DO NOT DELETE!) the VM** so compute cost drops to `INR 0/hr` while 100% of cloud progress remains safely preserved until flashing succeeds.

## Phase 5 — User Manual `adb sideload` Flash (Default: Dirty Flash), 100% Post-Reboot Audit & Post-Flash Cloud Deletion / Billing Disable
1. **User Manual Flashing Preference (STRICT):**
   - Provide copy-paste `adb sideload` commands; **the user always manually flashes the ROM** (**Default Pathway = Dirty Flash keeping 100% of apps, data & enrolled fingerprint**; Clean Flash only when strictly required).
2. **Automatic Part — 100% Every-Component Post-Reboot Audit (Every Single Time):**
   - Under **permanent master diagnostic control** over Realme 5s (`180fe330`), after **every** new build and device reboot (`sys.boot_completed=1`), **automatically check every single component every single time** (OS version, `ro.build.version.security_patch`, Google Play System Update Mainline APEXes, Play Store, Play Services, TrustZone + AIDL fingerprint reboot persistence, WebView/Chrome, System Intelligence, Camera, Audio, Wi-Fi/BT, 4G LTE/VoLTE RIL, GPS, all 21 Sensors, Widevine DRM, Thermal, Battery, `0` crashes/ANRs, `0` SELinux denials), ending with `adb unroot` (Rooted debugging OFF).
3. **Final Zero-Leak Teardown ONLY After Successful Flash (`teardown_after_flash_success.ps1`):**
   - **STRICT RULE:** **ONLY AFTER** the user has successfully flashed the update via `adb sideload` and the 100% post-reboot audit confirms the new update boots and works cleanly, run `windows_orchestrator\teardown_after_flash_success.ps1` to **delete all GCP VMs and persistent disks (`0` instances, `0` disks), completely disable Google Cloud billing (`billingEnabled: false`)**, and update `C:\r5x_pixelos17\FIRMWARE_BUILD_LEDGER.json`.
4. **Closed-Loop Zero-Termination Autonomous Self-Healing & Eternal GitHub Vault Rule (FOREVER):**
   - **Never Delete VM on Error:** Never delete (`gcloud compute instances delete`) a cloud VM on any build error. Preserve 100% of VM data (keep VM warm for instant online fix-and-resume, or pause/`STOP` at `INR 0/hr` when offline), autonomously fix the error, commit + push permanently to `github.com/muhammadammarakhtar/*`, integrate into the VM, and resume compilation continuously until `BUILD_COMPLETE_MARKER_SUCCESS`.
   - **Learn & Adapt Every Single Build:** Encode every solved issue into Stage-4 self-healing scanners (`tools/auto_heal_vendor_bp.py`, kernel Clang auto-healer) and the Minute-1 all-55-HAL Early Compile Gate in `05_gcp_autonomous_master_build.sh`.
   - **Post-Flash Eternal Private GitHub Vault (Strictly AFTER Successful Flash + 100% Rooted OS Audit):** After every successful flash, 100% rooted ADB audit (`adb unroot` at end), and cloud teardown (`billingEnabled: false`), sync 100% of the `"AOSP"` conversation (`909312c4-daa5-43d8-b815-ed650f610afa` transcripts, artifacts, checkpoints), `GEMINI.md`, `C:\r5x_pixelos17\` scripts/ledger/checksums/backups, and a 1-click PC-reset restore bootstrap into `github.com/muhammadammarakhtar/r5x-aosp-eternal-vault` (private) so zero data can ever be lost across a full PC reset.
