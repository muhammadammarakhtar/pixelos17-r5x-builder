# PixelOS Android 17 (`seventeen` — Nov 1, 2026 ASB) Builder Toolkit for Realme 5s (`RMX1925` / `r5x`)

This directory contains ready-to-run automation scripts accompanying your **Zero-to-100 Master Encyclopedia**:

1. `local_manifests/r5x.xml` — Pulls the Android 17 unified `r5x` device tree, vendor blobs, Linux `4.14.357-openela` kernel (`SM6125`/`trinket`), and Egistec fingerprint HAL.
2. `01_setup_linux_build_env.sh` — Installs every required compiler dependency, Git LFS, Google `repo`, legacy ncurses libraries, and 64 GB swap protection on Ubuntu 22.04/24.04 LTS.
3. `02_sync_pixelos17_r5x.sh` — Initializes `PixelOS-AOSP/android_manifest.git -b seventeen --git-lfs`, installs `r5x.xml`, syncs the tree, pulls LFS blobs, and verifies `RELEASE_PLATFORM_SECURITY_PATCH` is `"2026-11-01"`.
4. `03_adapt_tree_and_keys.sh` — Generates `custom_r5x.mk`, updates `AndroidProducts.mk`, enables `BOARD_EXT4_SHARE_DUP_BLOCKS := true` for the 6.56 GB Retrofit Dynamic Super partition, and generates your private RSA `release-keys`.
5. `04_build_rom_and_recovery.sh` — Compiles **both** `out/target/product/r5x/recovery.img` (PixelOS Android 17 Recovery) and `out/target/product/r5x/PixelOS_r5x-17.0-YYYYMMDD-HHMM.zip` (your Unofficial PixelOS Android 17 ROM).
6. `05_gcp_autonomous_master_build.sh` — Single-pass zero-error GCP builder restoring private RSA `release-keys` and packaging signed `PixelOS_r5x-17.0-Recovery-Sideload.zip` + OTA ROM ZIP + `SHA256SUMS.txt`.

## Permanent Android 17 (`cp2a`) Fixes Committed Across `muhammadammarakhtar` Forks

- **`muhammadammarakhtar/android_vendor_lineage` (`d14e854`) + `android_manifest` (`08b6e02`):**
  - Overrides `cp2a` `android.os.native_app_zygote` and `android.os.native_framework_prototype` to `DISABLED` (`READ_ONLY`), routing Chromium/WebView/Google App `NativeOnlySandboxedProcessService` cleanly through `zygote64` instead of `zygote_next` (eliminating WebView/Chrome/Google App crashes and `ProcStart` system-wide lockups on Linux 4.14).
  - Overrides `cp2a` `android.app.privatecompute.flags.enable_pcc_framework_support`, `adopt_pcc_framework_for_hotword_detection`, and `android.service.personalcontext.enforce_personal_context_pcc_access_control` to `DISABLED` (`READ_ONLY`), keeping `com.google.android.as` (**Android System Intelligence**) under its real app UID (`10119` instead of unfinished PCC UID `30119`) and fixing `SecurityException: Caller claimed bogus packageName: com.google.android.as` and `WRITE_SECURE_SETTINGS` crashes.
- **`muhammadammarakhtar/kernel_realme_sm6125` (`a20ab0115ad7`):** Backports full `clone3()` (`CLONE_CLEAR_SIGHAND`, `CLONE_PIDFD`, `arm64: copy_thread_tls`), enables `CONFIG_UCLAMP_TASK` + `CONFIG_UCLAMP_TASK_GROUP`, fixes `sched_setattr`, and merges `LineageOS/android_kernel_qcom_sm8150`.
- **`muhammadammarakhtar/vendor_realme_r5x` (`b3cbe53`):** Syncs `lahaina` Adreno OpenGL ES, Vulkan, `mapper@4.0`, and KBC GPU blobs with the Android 17 device tree while preserving `android.frameworks.displayservice@1.0`.
- **`muhammadammarakhtar/android_device_realme_r5x` (`742a71a`):** Fixes `aidl/fingerprint` V4 HAL (`hat.version = HW_AUTH_TOKEN_VERSION` zero-initialization for FPC `F_1511` QSEE TA & Egistec `E_520`, race-free single `Error::CANCELED` delivery in `OppoDevice`/`RbsDevice`/`Session::cancel`, `LockoutTracker` member initialization, `setActiveGroup` ordering and `/data/vendor_de/{}/fpdata` path) and sets `persist.zygote.zygote_next.start_on_boot=false`.
