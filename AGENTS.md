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

## Phase 4 — Clean Cloud Build From GitHub at Maximum VM Potential, Zero-Wasted-Build Download Protection & Zero-Leak Cloud Teardown
1. **Always Maximum Hardware / Kernel / I/O Configuration (STRICT):** Provision the highest vCPU, RAM, and SSD IOPS allowed by the cloud account and ALWAYS apply maximum Linux kernel, memory, I/O, and scheduler tunings (`vm.dirty_ratio=40`, `vm.dirty_background_ratio=10`, `vm.swappiness=10`, `vm.vfs_cache_pressure=50`, `2048 KB` block read-ahead, `performance` CPU governor, `-10` nice priority on `siso`/`ninja`/`soong_build`, `50G+` compressed `ccache`, high-speed SSD `out` bind-mount, and `-j$(nproc --all)`), pulling **100% from `github.com/muhammadammarakhtar/*`**.
2. **Zero-Wasted-Build Download Protection (NEVER Delete a Completed Build Before Local SHA-256 Verification):**
   - Always pass a Minute-1 live download + `.NET SHA256` stream-hash self-test on the VM **before** starting compilation.
   - Download `recovery.img`, `vbmeta.img`, `PixelOS_r5x-17.0-Recovery-Sideload.zip`, and the signed OTA ROM `.zip` via direct `scp.exe` (with `gcloud compute scp` fallback and Wi-Fi reconnect wait), verifying every SHA-256 hash via `.NET SHA256` against `SHA256SUMS.txt`.
   - If any post-build download ever fails after `BUILD_COMPLETE_MARKER_SUCCESS`, **STOP (`gcloud compute instances stop`) — NEVER DELETE — the VM**, dropping CPU/RAM cost to zero while preserving 100% of the compiled ROM on disk for instant recovery.
3. **Immediate Cloud Teardown After Local Verification:** As soon as all 4 deliverables pass local SHA-256 verification, immediately delete all GCP VM instances and persistent disks (`0` instances, `0` disks) and unlink GCP billing (`billingEnabled: false`).

## Phase 5 — User Manual Flash (Default: Dirty Flash / Zero Data Loss), 100% Deep Live Verification & Closed-Loop Error Resolution
1. **User Manual Flashing Preference (STRICT):**
   - Inform the user immediately upon build + SHA-256 download + cloud teardown completion; **the user always manually flashes the ROM** (never auto-flash the ROM without letting the user run the flash manually).
   - **Default Pathway = Dirty Flash (In-Place Signed OTA Upgrade via `UPGRADE_KEEP_DATA_PIXELOS17.bat`):** Always prepare and default to Dirty Flash (signed with the same private RSA-2048 `release-keys`) so the user loses **0% of their apps, files, or settings**. Recommend Clean Flash (`FLASH_FIXED_PIXELOS17.bat`) **only** when strictly required by an incompatible partition/encryption change.
2. **Automatic Part — 100% Every-Component Post-Reboot Audit (Every Single Time):** Under **permanent master diagnostic control** over Realme 5s (`180fe330`), after **every** new build and device reboot (`sys.boot_completed=1`), **automatically check every single component every single time**: OS version, security patch (`ro.build.version.security_patch`), Google Play System Update / Mainline APEXes, Google Play Store & Google Play Services, `logcat -b crash`, `dumpsys dropbox`, `dmesg` SELinux `avc: denied`, WebView/Chrome/Google App, Android System Intelligence, Fingerprint `FPC F_1511` / `Egistec E_520` persistence across reboots, Camera, Audio, Wi-Fi/BT, RIL/IMS, GPS, Sensors, DRM Widevine, HW Codecs, Thermal, and Battery/Charging. Final OS state must be unrooted (`adb unroot`, Rooted debugging OFF) with no Play Integrity/attestation spoofing.
3. **Closed-Loop Bugfix Rule:** If any build error or runtime bug is encountered—or reported later by the user—immediately diagnose and test the fix live via ADB first (Phase 3.1) → commit & push permanently to `github.com/muhammadammarakhtar/*` (Phase 3.2) → rebuild cleanly from GitHub (Phase 4) → flash & verify 100% live (Phase 5).
