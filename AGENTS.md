# Mandatory Engineering Rules for PixelOS 17 (`r5x` / Realme 5s `RMX1925`)

Whenever fixing any bug, updating any component, or building PixelOS for Realme 5s (`RMX1925` / `r5x`), **ALWAYS** obey this strict chronological pipeline without exception:

1. **Test Live via ADB First:**
   - Connect to the physical Realme 5s (`180fe330`) via `C:\r5x_pixelos17\platform-tools\adb.exe`.
   - Reproduce/inspect logs, test any runtime-verifiable hypothesis or patch live on the device first, and confirm it passes before committing.
2. **Commit & Push Permanently to GitHub (`github.com/muhammadammarakhtar/*`) BEFORE Building:**
   - Every fix across manifest, framework/vendor (`android_vendor_lineage`), device tree (`android_device_realme_r5x`), proprietary blobs (`vendor_realme_r5x`), kernel (`kernel_realme_sm6125`), or builder scripts (`pixelos17-r5x-builder`) MUST be committed (using LF line endings) and pushed permanently to `https://github.com/muhammadammarakhtar` **prior** to starting any ROM build.
   - Keep `muhammadammarakhtar/r5x-private-signing-keys` strictly **private** and sign all builds with the same RSA `release-keys`.
3. **Build Cleanly From GitHub & Conserve Cloud Credits:**
   - Pull strictly from `github.com/muhammadammarakhtar/*` during cloud builds.
   - Never leave any GCP VM, persistent disk, or active billing link running after downloading and SHA-256 verifying deliverables (`0` instances, `0` disks, `billingEnabled: false`).
4. **Flash & Verify 100% Live via ADB:**
   - Flash updated Recovery + ROM via ADB sideload, wait for boot completion, and audit every fixed component and hardware/software subsystem live via ADB (`0` crashes, `0` SELinux `avc: denied`). No root and no Play Integrity/attestation spoofing.
