# Quota & Engineering Checkpoint — 100% Build, SHA-256 Download & Cloud Teardown COMPLETE (2026-12-14)

- **Cloud & Billing Status (`0` Active Cloud Cost):**
  - GCP VM `pixelos17-monster` & all disks: **DELETED (`0` remaining)**
  - GCP Billing (`project-4eb0cf4b-67ee-40cb-b5f`): **UNLINKED (`billingEnabled: false`)**
- **Verified Local Deliverables in `C:\r5x_pixelos17\` (100% `.NET SHA256` Match):**
  - `recovery.img` (`67,108,864` bytes) -> `8a29a1ab1a6882b964eb74949120b5633c3a23e84ad51f8f758355f563dd9791`
  - `vbmeta.img` (`65,536` bytes) -> `4b568801543d448fb2b142402e105b7dd74f6d2710bc68d48d14c11a72177bbf`
  - `PixelOS_r5x-17.0-Recovery-Sideload.zip` (`67,178,357` bytes, signed with private RSA-2048 `release-keys`) -> `0d20b74729fa087000bdc26ddffb63c1af4b00643fd499b93b16f10d7adf5714`
  - `PixelOS_r5x-17.0-20261214-0231.zip` (`2,629,495,937` bytes, signed with private RSA-2048 `release-keys`) -> `469422cd056221895b79f218d337d39091bf54626beb493436017396e6ede5a4`
- **Verified Inside Built ROM Images Before Teardown:**
  - `ro.build.version.security_patch=2026-12-01`
  - `ro.build.tags=release-keys`
  - Latest Pixel GMS-17 (`Phonesky` Play Store, `PrebuiltGmsCore` Play Services, Pixel Flagship Suite) + Dec 2026 Mainline `apex36` Google Play System Update modules
  - `/vendor/bin/hw/vendor.oppo.hardware.biometrics.fingerprint@2.1-service` @ `0x01ad94` == `0xd503201f` (`NOP`)
  - `/vendor/bin/hw/android.hardware.biometrics.fingerprint-service.r5x` with `mSyncCv` 200ms TrustZone barrier + `r5x_fids` persistent cache + `rem=9999` / `1001,1002` / `createSession()` fixes
- **Next Steps:**
  1. User manually dirty-flashes updated recovery + ROM keeping 100% of apps & data via `C:\r5x_pixelos17\UPGRADE_KEEP_DATA_PIXELOS17.bat` (and enables Rooted debugging for core audit).
  2. Automatic 100% Every-Component Post-Reboot Core Audit on Realme 5s (`180fe330`), ending with `adb unroot` & Rooted debugging OFF.
  3. After user manually confirms fingerprint reboot persistence is 100% eradicated: thorough GCP high-power VM quota upgrade guide (`32-64+ vCPU`, `128-256 GiB RAM`, high-IOPS SSD).
