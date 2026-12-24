# Saved Progress Checkpoint — PixelOS Android 17 QPR2 (`seventeen-qpr2` / `CP4A`) Safely Stopped & 100% Preserved (2026-12-24 23:35 IST)

- **Cloud VM State (`INR 0/hr` Compute Cost — 100% Progress Preserved on Persistent Disks):**
  - Instance: `pixelos17-monster` in `us-central1-a` (`n2-custom-12-98304` — **`TERMINATED` / `STOPPED` = `INR 0/hr` CPU & RAM cost**, NOT deleted).
  - Preserved Source Disk (`/mnt/srcdisk` — `1000 GB`): **`258 GB` / `770` git repositories 100% synced** on Android 17 QPR2 (`seventeen-qpr2` / `CP4A`, `2026-12-05` Security Patch + `proprietary_vendor_pixel_gms-17.2`) + `50 GB` compressed `ccache`.
  - Preserved Build Output Disk (`/ssd_out` — `250 GB pd-ssd`): **`73 GB` / `138,090+` of `248,973` targets (`55.4%+`) already compiled** and ready for instant incremental resume (`SKIP_REPO_SYNC=1`).
- **All Fixes Permanently Committed & Pushed to `github.com/muhammadammarakhtar/*`:**
  1. `muhammadammarakhtar/android_manifest` (`seventeen-qpr2`) -> `19262b2d6e8a`
  2. `muhammadammarakhtar/android_vendor_lineage` (`seventeen-qpr2`) -> `818d9830efaa` (`CP4A` release config + Linux 4.14 `native_app_zygote=DISABLED`, `native_framework_prototype=DISABLED` & 3 PCC `UID 30119` flags `DISABLED`)
  3. `muhammadammarakhtar/android_device_realme_r5x` (`pixelos-17`) -> **`7dc71d4d`** (`ro.bpf.kver_override=5.15.136`, `gps/utils/LocIpc.h` C++23 `unique_ptr<LocIpcRecver>` fix, `BoardConfig.mk` unpinned `LLVM_AOSP_PREBUILTS_VERSION` `clang-r596125` kernel/header compiler fix, `gps/android/utils/battery_listener.cpp` `<mutex>` + `<condition_variable>` C++23 fix, plus all verified fingerprint & boot fixes)
  4. `muhammadammarakhtar/vendor_realme_r5x` (`android-17`) -> **`394091e`** (`@2.1-service` `0x01ad94 -> 0xd503201f` `NOP` + 250 `_vendor` HIDL `shared_libs` links for Android 17 QPR2)
  5. `muhammadammarakhtar/kernel_realme_sm6125` (`android-17`) -> `204bb51dd76f` (`CONFIG_CRYPTO_SHA1=y`, Linux `4.14.357-openela`)
  6. `muhammadammarakhtar/local_manifest` (`pixelos-17`) -> `23556007e8a4`
  7. `muhammadammarakhtar/pixelos17-r5x-builder` (`main`) -> **`11a1b65+`** (`auto_poweroff_if_pc_offline.sh` race fix, `resolve_live_vm.ps1` zero-timeout viewer, `tools/auto_heal_vendor_bp.py`, and all-55-HAL Early Compile Gate)
- **Strict Resume Procedure When User Returns:**
  1. Start `TERMINATED` `pixelos17-monster` (if auto-stopped while PC was off), verify `BUILD_COMPLETE_MARKER_SUCCESS`, download & `.NET SHA256`-verify all 4 deliverables (`recovery.img`, `vbmeta.img`, `PixelOS_r5x-17.0-Recovery-Sideload.zip`, `PixelOS_r5x-*.zip`) into `C:\r5x_pixelos17\`, and **IMMEDIATELY `STOP` (`gcloud compute instances stop`, DO NOT DELETE YET!) the VM** so compute cost stays `INR 0/hr` while 100% of cloud progress remains saved.
  2. Provide copy-paste `adb sideload` dirty-flash commands for user manual flashing.
  3. **STRICTLY ONLY AFTER** user successfully flashes via `adb sideload` and the automatic **100% every-component post-reboot ADB audit** passes (`adb unroot` at end): run `windows_orchestrator\teardown_after_flash_success.ps1` to delete the VM + all disks (`0` remaining) and completely disable Google Cloud billing (`billingEnabled: false`).
