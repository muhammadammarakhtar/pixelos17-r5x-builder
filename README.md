# PixelOS Android 17 (`seventeen` — Nov 1, 2026 ASB) Builder Toolkit for Realme 5s (`RMX1925` / `r5x`)

This directory contains ready-to-run automation scripts accompanying your **Zero-to-100 Master Encyclopedia**:

1. `local_manifests/r5x.xml` — Pulls the Android 17 unified `r5x` device tree, vendor blobs, Linux `4.14.357-openela` kernel (`SM6125`/`trinket`), and Egistec fingerprint HAL.
2. `01_setup_linux_build_env.sh` — Installs every required compiler dependency, Git LFS, Google `repo`, legacy ncurses libraries, and 64 GB swap protection on Ubuntu 22.04/24.04 LTS.
3. `02_sync_pixelos17_r5x.sh` — Initializes `PixelOS-AOSP/android_manifest.git -b seventeen --git-lfs`, installs `r5x.xml`, syncs the tree, pulls LFS blobs, and verifies `RELEASE_PLATFORM_SECURITY_PATCH` is `"2026-11-01"`.
4. `03_adapt_tree_and_keys.sh` — Generates `custom_r5x.mk`, updates `AndroidProducts.mk`, enables `BOARD_EXT4_SHARE_DUP_BLOCKS := true` for the 6.56 GB Retrofit Dynamic Super partition, and generates your private RSA `release-keys`.
5. `04_build_rom_and_recovery.sh` — Compiles **both** `out/target/product/r5x/recovery.img` (PixelOS Android 17 Recovery) and `out/target/product/r5x/PixelOS_r5x-17.0-YYYYMMDD-HHMM.zip` (your Unofficial PixelOS Android 17 ROM).
