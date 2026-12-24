# Quota & Engineering Checkpoint — PixelOS Android 17 QPR2 (`seventeen-qpr2` / `CP4A`) Cloud Build Active (2026-12-24)

- **Active Cloud Build VM (PAUSED AT `INR 0/hr` FOR 5-HOUR QUOTA RESET):**
  - **5h Quota Guard Triggered (`0.34% <= 2%`, Gemini Weekly `54.14%`):** Resets at **`2026-12-24 12:13:54 PM IST` (`06:43:54Z`)**.
  - Instance: `pixelos17-monster` in `us-central1-a` (`n2-custom-12-98304` — **STOPPED / `TERMINATED` = `INR 0/hr` compute cost**) with **100% of `repo sync` (`770` repos / `250 GB`), Stage 4 passed gates, and `vendor_realme_r5x@394091e` fix preserved on `/mnt/srcdisk` + `/ssd_out`!**
  - **Exact 1-Step Resume Command When 5h Quota Resets:** Start `pixelos17-monster`, update `C:\r5x_pixelos17\current_vm_ip.txt`, sync `vendor/realme/r5x` to `origin/android-17` (`394091e`), and launch `tmux` session `pos17` with **`SKIP_REPO_SYNC=1 bash ~/05_gcp_autonomous_master_build.sh`** + `live_dash.sh` + `setsid -f ~/auto_poweroff_if_pc_offline.sh` + `attach_dec2026_monitor.ps1` (jumps straight into Stage 5 compilation in seconds without re-running `repo sync`!).
- **All GitHub Repositories Synced & Pushed Before Build (`github.com/muhammadammarakhtar/*`):**
  1. `muhammadammarakhtar/android_manifest` (`seventeen-qpr2`) -> `19262b2d6e8a` (tracks `android-17.0.0_r2` + `PixelOS-AOSP/proprietary_vendor_pixel_gms-17.2` + `muhammadammarakhtar/android_vendor_lineage`)
  2. `muhammadammarakhtar/android_vendor_lineage` (`seventeen-qpr2`) -> `818d9830efaa` (`CP4A` release config + Linux 4.14 `native_app_zygote=DISABLED`, `native_framework_prototype=DISABLED` & 3 PCC `UID 30119` System Intelligence flags `DISABLED`)
  3. `muhammadammarakhtar/android_device_realme_r5x` (`pixelos-17`) -> `6817d7cdb82f` (bumped `ro.bpf.kver_override=5.15.136` for Android 17 QPR2 + `OppoDevice` `mSyncCv` TrustZone barrier + `r5x_fids` persistence + `custom_r5x.mk` + `BOARD_EXT4_SHARE_DUP_BLOCKS := true`)
  4. `muhammadammarakhtar/vendor_realme_r5x` (`android-17`) -> `394091e` (`@2.1-service` `0x01ad94 -> 0xd503201f` `NOP` + 250 `_vendor` HIDL `shared_libs` links for Android 17 QPR2 removed QTI HIDL interfaces)
  5. `muhammadammarakhtar/kernel_realme_sm6125` (`android-17`) -> `204bb51dd76f` (`CONFIG_CRYPTO_SHA1=y`, Linux `4.14.357-openela`)
  6. `muhammadammarakhtar/local_manifest` (`pixelos-17`) -> `23556007e8a4`
  7. `muhammadammarakhtar/pixelos17-r5x-builder` (`main`) -> `debb955`
- **Strict Resume Procedure When User Returns:**
  1. Start `TERMINATED` `pixelos17-monster` (if auto-stopped while PC was off), verify `BUILD_COMPLETE_MARKER_SUCCESS`, download & `.NET SHA256`-verify all 4 deliverables (`recovery.img`, `vbmeta.img`, `PixelOS_r5x-17.0-Recovery-Sideload.zip`, `PixelOS_r5x-*.zip`) into `C:\r5x_pixelos17\`, and **IMMEDIATELY `STOP` (`gcloud compute instances stop`, DO NOT DELETE YET!) the VM** so compute cost stays `INR 0/hr` while 100% of cloud progress remains saved.
  2. Provide copy-paste `adb sideload` dirty-flash commands for user manual flashing.
  3. **STRICTLY ONLY AFTER** user successfully flashes via `adb sideload` and the automatic **100% every-component post-reboot ADB audit** passes (`adb unroot` at end): run `windows_orchestrator\teardown_after_flash_success.ps1` to delete the VM + all disks (`0` remaining) and completely disable Google Cloud billing (`billingEnabled: false`).
