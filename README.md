# PixelOS Android 17 (`seventeen` — Nov 1, 2026 ASB) Builder Toolkit for Realme 5s (`RMX1925` / `r5x`)

This repository contains the end-to-end automated cloud builder, local manifests, and permanent Android 17 engineering documentation for **Realme 5s (`RMX1925` / unified codename `r5x`, Qualcomm `SM6125` / `trinket`)**.

## Mandatory 5-Stage Engineering & Update Chronology

Every future bugfix, kernel patch, vendor update, or ROM modification **MUST** strictly follow this exact order:

1. **Stage 1 — Live Device Diagnosis & Live ADB Test First:**
   - Diagnose and test candidate fixes live on the connected Realme 5s (`serial: 180fe330`) via ADB whenever runtime-testable (`adb logcat`, `dumpsys`, properties, HAL inspection, SELinux audit) and confirm the root cause and fix behavior pass cleanly before touching any cloud build.
2. **Stage 2 — Save Permanently to `github.com/muhammadammarakhtar/*` First:**
   - Commit and push every verified source change permanently to the corresponding repository under `https://github.com/muhammadammarakhtar` **before** launching any ROM/kernel compilation. Never build from ephemeral unpushed VM edits.
3. **Stage 3 — Clean Cloud Build From GitHub:**
   - Launch `05_gcp_autonomous_master_build.sh`, pulling strictly from `github.com/muhammadammarakhtar/*` and signing with the private RSA `release-keys` (`muhammadammarakhtar/r5x-private-signing-keys`, strictly private).
4. **Stage 4 — SHA-256 Verified Download & Immediate Zero-Leak Cloud Teardown:**
   - Download `recovery.img`, `vbmeta.img`, `PixelOS_r5x-17.0-Recovery-Sideload.zip`, and `PixelOS_r5x-17.0-YYYYMMDD-HHMM.zip`, verify every SHA-256 checksum against `SHA256SUMS.txt`, immediately delete all GCP VMs and disks (`0` remaining), and unlink GCP billing (`billingEnabled: false`).
5. **Stage 5 — ADB Sideload Flash & 100% Post-Flash Live Device Audit:**
   - Flash updated Recovery + ROM via ADB sideload and verify all subsystems and target bugfixes live via ADB (`0` crashes, `0` SELinux denials). If any error is reported later, repeat from **Stage 1**.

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
| `muhammadammarakhtar/android_manifest` | `seventeen` | `08b6e0211e9d` | Maps `vendor/lineage` in `snippets/pixelos.xml` to `muhammadammarakhtar/android_vendor_lineage`. |
| `muhammadammarakhtar/local_manifest` | `pixelos-17` | `main/pixelos-17` | Points `device/realme/r5x`, `vendor/realme/r5x`, and `kernel/realme/r5x` exclusively to `muhammadammarakhtar` forks. |
| `muhammadammarakhtar/android_vendor_lineage` | `seventeen` | `d14e8547dd50` (on `1d05eaa`) | **1)** Overrides `cp2a` `android.os.native_app_zygote` & `android.os.native_framework_prototype` to `DISABLED` (`READ_ONLY`), routing WebView/Chrome/Google App isolated sandboxed services through `zygote64` instead of broken `zygote_next` (eliminates app crashes & `ProcStart` system-wide freeze).<br>**2)** Overrides `cp2a` `android.app.privatecompute.flags.enable_pcc_framework_support`, `adopt_pcc_framework_for_hotword_detection`, and `enforce_personal_context_pcc_access_control` to `DISABLED` (`READ_ONLY`), keeping **Android System Intelligence** (`com.google.android.as`) under real app UID `10119` instead of unfinished PCC UID `30119` (eliminates `UiModeManagerService` & `WRITE_SECURE_SETTINGS` crashes). |
| `muhammadammarakhtar/android_device_realme_r5x` | `pixelos-17` | `742a71aa9b3b` | Fixes `aidl/fingerprint` V4 HAL (`hat.version = HW_AUTH_TOKEN_VERSION` (`0`) + safe MAC copy in `Legacy2Aidl.h` & `Session.cpp` for FPC `F_1511` QSEE TA & Egistec `E_520`; race-free single `Error::CANCELED` callback across `OppoDevice`, `RbsDevice`, and `Session::cancel`; `LockoutTracker` member initialization & lockout check; `setActiveGroup` ordering & `/data/vendor_de/{}/fpdata` store path) and sets `persist.zygote.zygote_next.start_on_boot=false`. |
| `muhammadammarakhtar/vendor_realme_r5x` | `android-17` | `b3cbe53efe46` | Syncs `lahaina` Adreno OpenGL ES, Vulkan, KBC, `libVkLayer_q3dtools`, `vendor.qti.qspmhal@1.0`, and `mapper@4.0` GPU blobs while preserving `android.frameworks.displayservice@1.0`. |
| `muhammadammarakhtar/kernel_realme_sm6125` | `android-17` | `4e3df1246aa2` (on `a20ab0115ad7`) | Backports full `clone3()` (`CLONE_CLEAR_SIGHAND`, `CLONE_PIDFD`, `arm64: copy_thread_tls`), enables `CONFIG_UCLAMP_TASK=y` & `CONFIG_UCLAMP_TASK_GROUP=y`, merges `LineageOS/android_kernel_qcom_sm8150` & `qpnp-qg`, preserves Android 17 BPF & UFFD GC configs, and defines `get_params()` in `kernel/sched/core.c` for `SCHED_FLAG_KEEP_PARAMS`. |
| `muhammadammarakhtar/r5x-private-signing-keys` | `main` (`private`) | `0b0301e169ac` | Stores private RSA `release-keys` (`vendor/lineage-priv/keys`) enabling seamless signed OTA upgrades without data loss. |
