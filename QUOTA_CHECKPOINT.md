# Engineering Checkpoint — PixelOS Android 17 QPR2 (`seventeen-qpr2` / `CP4A`) Stage 5 Compilation Active (2026-12-24)

- **Active Cloud Build VM (STAGE 5 COMPILATION LIVE via `SKIP_REPO_SYNC=1`):**
  - Instance: `pixelos17-monster` in `us-central1-a` (`n2-custom-12-98304` — `12 vCPU, 96 GiB RAM`, `250 GB pd-ssd` `/ssd_out` bind-mounted onto `out` + `1000 GB` persistent `srcdisk`).
  - Quota-Check Overhead Abolished: Per user command (`2026-12-24 12:23 IST`), manual per-turn quota checking (`check_quota.ps1`) is permanently removed so cloud builds run continuously without interruption.
  - PC-Offline Cloud Auto-Stop Guard (`auto_poweroff_if_pc_offline.sh`): **ACTIVE & RACE-PROOFED** (automatically transitions VM to `TERMINATED` / `STOPPED` = `INR 0/hr` compute cost 11 minutes after `BUILD_COMPLETE_MARKER_SUCCESS` while preserving 100% of progress & signed ROM on persistent disk).
- **All GitHub Repositories Synced & Pushed Before Build (`github.com/muhammadammarakhtar/*`):**
  1. `muhammadammarakhtar/android_manifest` (`seventeen-qpr2`) -> `19262b2d6e8a` (tracks `android-17.0.0_r2` + `PixelOS-AOSP/proprietary_vendor_pixel_gms-17.2` + `muhammadammarakhtar/android_vendor_lineage`)
  2. `muhammadammarakhtar/android_vendor_lineage` (`seventeen-qpr2`) -> `818d9830efaa` (`CP4A` release config + Linux 4.14 `native_app_zygote=DISABLED`, `native_framework_prototype=DISABLED` & 3 PCC `UID 30119` System Intelligence flags `DISABLED`)
  3. `muhammadammarakhtar/android_device_realme_r5x` (`pixelos-17`) -> `aed03d36` (dropped removed `r563880c` kernel Clang override so `generated_kernel_includes` & Linux `4.14.357` use `LLVM_AOSP_PREBUILTS_VERSION` `clang-r596125` + `gps/utils/LocIpc.h` C++23 `unique_ptr<LocIpcRecver>` fix + `ro.bpf.kver_override=5.15.136` + `OppoDevice` `mSyncCv` TrustZone barrier + `r5x_fids` persistence + `custom_r5x.mk` + `BOARD_EXT4_SHARE_DUP_BLOCKS := true`)
  4. `muhammadammarakhtar/vendor_realme_r5x` (`android-17`) -> `394091e` (`@2.1-service` `0x01ad94 -> 0xd503201f` `NOP` + 250 `_vendor` HIDL `shared_libs` links for Android 17 QPR2 removed QTI HIDL interfaces)
  5. `muhammadammarakhtar/kernel_realme_sm6125` (`android-17`) -> `204bb51dd76f` (`CONFIG_CRYPTO_SHA1=y`, Linux `4.14.357-openela`)
  6. `muhammadammarakhtar/local_manifest` (`pixelos-17`) -> `23556007e8a4`
  7. `muhammadammarakhtar/pixelos17-r5x-builder` (`main`) -> `debb955`
- **Strict Resume Procedure When User Returns:**
  1. Start `TERMINATED` `pixelos17-monster` (if auto-stopped while PC was off), verify `BUILD_COMPLETE_MARKER_SUCCESS`, download & `.NET SHA256`-verify all 4 deliverables (`recovery.img`, `vbmeta.img`, `PixelOS_r5x-17.0-Recovery-Sideload.zip`, `PixelOS_r5x-*.zip`) into `C:\r5x_pixelos17\`, and **IMMEDIATELY `STOP` (`gcloud compute instances stop`, DO NOT DELETE YET!) the VM** so compute cost stays `INR 0/hr` while 100% of cloud progress remains saved.
  2. Provide copy-paste `adb sideload` dirty-flash commands for user manual flashing.
  3. **STRICTLY ONLY AFTER** user successfully flashes via `adb sideload` and the automatic **100% every-component post-reboot ADB audit** passes (`adb unroot` at end): run `windows_orchestrator\teardown_after_flash_success.ps1` to delete the VM + all disks (`0` remaining) and completely disable Google Cloud billing (`billingEnabled: false`).
