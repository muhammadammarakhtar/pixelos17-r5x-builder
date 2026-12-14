# PixelOS Android 17 (`seventeen` — Dec 1, 2026 ASB + Latest Google Play System Update / Pixel Flagship Suite) Builder Toolkit for Realme 5s (`RMX1925` / `r5x`)

This repository contains the end-to-end automated cloud builder, local manifests, and permanent Android 17 engineering documentation for **Realme 5s (`RMX1925` / unified codename `r5x`, Qualcomm `SM6125` / `trinket`)** — permanently maintaining parity with the **latest flagship Google Pixel** across Major Android OS, Monthly Security Patches (`RELEASE_PLATFORM_SECURITY_PATCH`), Google Play System Updates (Mainline APEX modules), Google Play Store, Google Play Services (`vendor/pixel/gms`), and upstream Realme `r5x` improvements.

## Mandatory Engineering, Monthly Security Patch & Major OS Upgrade Chronology

Every future **Monthly Security Patch (ASB)**, **Major Android OS / QPR Upgrade**, or **Bugfix** **MUST** strictly follow this exact chronological order (see `AGENTS.md` for full enforcement rules):

1. **Stage 1 — Extract & Sync Official PixelOS Upstream (`PixelOS-AOSP` & `PixelOS-Devices`) First:**
   - Pull the latest monthly security patches (`RELEASE_PLATFORM_SECURITY_PATCH`), framework/vendor/aconfig updates, changelogs, and official Qualcomm device adaptations from `https://github.com/PixelOS-AOSP` and `https://github.com/PixelOS-Devices`, merging them into `muhammadammarakhtar/android_manifest` and `muhammadammarakhtar/android_vendor_lineage` while preserving required `r5x` fixes.
2. **Stage 2 — Audit & Fork All Upstream Realme `r5x` / `RMX1925` Modules & Dependencies:**
   - Audit official `r5x` / `trinket` / `SM6125` GitHub orgs (`realme-trinket-devs`, `PixelOS-Devices`, `LineageOS` `sm6125`/`qcom`, and active `r5x` maintainers) for any new modules, HALs, proprietary blobs, kernel commits, configs, or Realme 5s (`RMX1925`)-exclusive changes.
   - Fork any newly required repository/dependency directly into `https://github.com/muhammadammarakhtar/*`, wire it into `muhammadammarakhtar/local_manifest` (`r5x.xml`), and merge upstream updates into `android_device_realme_r5x`, `vendor_realme_r5x`, and `kernel_realme_sm6125`.
3. **Stage 3 — Live Device Diagnosis/Test via ADB & Permanent Push to `github.com/muhammadammarakhtar/*` BEFORE Building:**
   - Test candidate runtime fixes live on the connected Realme 5s (`serial: 180fe330`) via ADB first whenever runtime-testable, then commit (LF line endings) and push **every** upstream sync, new forked dependency, and fix permanently to `https://github.com/muhammadammarakhtar/*` **before** launching any ROM/kernel compilation.
4. **Stage 4 — Clean Cloud Build From GitHub, SHA-256 Download & Zero-Leak Cloud Teardown:**
   - Launch `05_gcp_autonomous_master_build.sh` pulling strictly from `github.com/muhammadammarakhtar/*` and signing with private RSA `release-keys` (`muhammadammarakhtar/r5x-private-signing-keys`), verify all SHA-256 checksums against `SHA256SUMS.txt`, immediately delete all GCP VMs and disks (`0` remaining), and unlink GCP billing (`billingEnabled: false`).
5. **Stage 5 — User Manual Flash (Default: Dirty Flash Keeping 100% Data), 100% Deep Live Audit & Closed-Loop Bugfix Cycle:**
   - Inform the user upon verified download & cloud teardown so the user can **manually flash** the ROM. **Default pathway is always Dirty Flash (`UPGRADE_KEEP_DATA_PIXELOS17.bat`, signed with private `release-keys`) so zero user data is ever lost**; Clean Flash (`FLASH_FIXED_PIXELOS17.bat`) is used only when strictly required. Then audit 100% of subsystems and bugfixes live via ADB (`0` crashes, `0` SELinux denials, unrooted). If any error is encountered or reported later, fix & test live via ADB → save permanently to `github.com/muhammadammarakhtar/*` → rebuild → tear down cloud → user manual flash & re-verify live.

---

## Builder Scripts

1. `local_manifests/r5x.xml` — Pulls `muhammadammarakhtar/android_device_realme_r5x` (`pixelos-17`), `muhammadammarakhtar/vendor_realme_r5x` (`android-17`), and `muhammadammarakhtar/kernel_realme_sm6125` (`android-17`).
2. `01_setup_linux_build_env.sh` — Installs Ubuntu 22.04/24.04 LTS compiler dependencies, Git LFS, Google `repo`, legacy ncurses libraries, and 64 GB swap protection.
3. `02_sync_pixelos17_r5x.sh` — Initializes `muhammadammarakhtar/android_manifest.git -b seventeen --git-lfs`, installs `r5x.xml`, syncs the tree, pulls LFS blobs, and verifies `RELEASE_PLATFORM_SECURITY_PATCH` (`2026-11-01`).
4. `03_adapt_tree_and_keys.sh` — Adapts `custom_r5x.mk`, `BOARD_EXT4_SHARE_DUP_BLOCKS := true`, and private RSA `release-keys`.
5. `04_build_rom_and_recovery.sh` — Compiles `recovery.img` and `PixelOS_r5x-17.0-YYYYMMDD-HHMM.zip`.
6. `05_gcp_autonomous_master_build.sh` — Single-pass zero-error GCP builder with INR credit safety watchdog, restoring private RSA `release-keys` and packaging signed `PixelOS_r5x-17.0-Recovery-Sideload.zip` + OTA ROM ZIP + `SHA256SUMS.txt`.

---

## Permanent Android 17 (`cp2a`) Fixes Committed Across `muhammadammarakhtar` Repositories

| Repository | Branch | Latest Verified Commit | Permanent Fixes Included |
| :--- | :--- | :--- | :--- |
| `muhammadammarakhtar/android_manifest` | `seventeen` | `e9856757d2d1` | Synced with latest `PixelOS-AOSP` **Dec 2026 ASB (`2026-12-01`)** & Mainline Google Play System Update repos (`system/apex`, `Media`, `CrashRecovery`, `CellBroadcastService`, `gsid`, `vendor/pixel/gms` `proprietary_vendor_pixel_gms-17`) while mapping `vendor/lineage` to `muhammadammarakhtar/android_vendor_lineage`. |
| `muhammadammarakhtar/local_manifest` | `pixelos-17` | `23556007e8a4` | Points `device/realme/r5x`, `vendor/realme/r5x`, and `kernel/realme/r5x` exclusively to `muhammadammarakhtar` forks. |
| `muhammadammarakhtar/android_vendor_lineage` | `seventeen` | `7f2af97c87fe` | Synced with latest `PixelOS-AOSP` **Dec 1, 2026 (`2026-12-01`) Security Patch** + Pixel flagship `enable_recents_window_blur`, while preserving:<br>**1)** `cp2a` `android.os.native_app_zygote` & `native_framework_prototype` = `DISABLED` (fixes WebView/Chrome/Google App crashes & `ProcStart` freeze).<br>**2)** `cp2a` PCC `UID 30119` flags = `DISABLED` (fixes **Android System Intelligence** `u0_a119` crashes). |
| `muhammadammarakhtar/android_device_realme_r5x` | `pixelos-17` | `b0c1b6936889` | Fixes `aidl/fingerprint` V4 HAL (`hat.version = HW_AUTH_TOKEN_VERSION` (`0`) + safe MAC copy; race-free `Error::CANCELED`; `LockoutTracker` init; **waits on `mSyncCv` for `oneway` TrustZone `onSyncTemplates` in `setActiveGroup()` + persists `r5x_fids` next to `user.db` so fingerprints survive every reboot forever**; drops bogus `onEnrollResult(fid=0, rem=9999)` & maps ColorOS `1001`/`1002` to `INSUFFICIENT`; retires stale open session in `createSession()` without `SIGABRT`; idempotent `Session::close()`) and sets `persist.zygote.zygote_next.start_on_boot=false`. |
| `muhammadammarakhtar/vendor_realme_r5x` | `android-17` | `49a8d5de4982` | Patches `vendor.oppo.hardware.biometrics.fingerprint@2.1-service` @ `0x01ad94` (`CBZ w24, 0x01afa4` -> `NOP` `0xd503201f`) so `fpc_set_active_group()` **always** queries QSEE TrustZone (`do_enumerate` -> `fpc_tee_get_finger_ids` -> `on_sync_templates`) on normal boot loads (eliminating `"Your fingerprint is no longer recognized"` across reboots from its core); plus `lahaina` Adreno OpenGL ES, Vulkan, KBC, `qspmhal@1.0`, `mapper@4.0`, and `displayservice@1.0`. |
| `muhammadammarakhtar/kernel_realme_sm6125` | `android-17` | `204bb51dd76f` | Proven rock-solid Linux `4.14.357-openela` (`SM6125` / `trinket`) with Android 17 BPF & UFFD GC configs, `CONFIG_CRYPTO_SHA1=y`, `CONFIG_SCHED_TUNE=y`, intact `trinket` thermal zones, and `qpnp-qg` battery SOC fix (permanently rejecting upstream's broken `-CONFIG_CRYPTO_SHA1=y` and partial `clone3()` without `CLONE_INTO_CGROUP`, enforced by hard pre-build gate in `05_gcp_autonomous_master_build.sh`). |
| `muhammadammarakhtar/r5x-private-signing-keys` | `main` (`private`) | `0b0301e169ac` | Stores private RSA `release-keys` (`vendor/lineage-priv/keys`) enabling seamless signed OTA upgrades without data loss. |
