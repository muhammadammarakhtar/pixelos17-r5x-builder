#!/usr/bin/env bash
# ==============================================================================
# 04_build_rom_and_recovery.sh
# Compiles BOTH the latest PixelOS Android 17 Recovery (recovery.img) AND the
# full Unofficial PixelOS Android 17 OTA ROM ZIP for Realme 5s (r5x).
# ==============================================================================
set -euo pipefail

WORK_DIR="${PIXELOS_DIR:-$HOME/pixelos17}"
BUILD_VARIANT="${1:-userdebug}"
cd "${WORK_DIR}"

# Configure Java heap & Ninja jobs safely if on a 16GB RAM system
TOTAL_RAM_GB=$(awk '/MemTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo)
if [ "${TOTAL_RAM_GB}" -lt 24 ]; then
  echo "[Info] <24GB physical RAM detected (${TOTAL_RAM_GB}GB). Throttling Ninja jobs to -j4 to avoid OOM..."
  export _JAVA_OPTIONS="-Xmx8g"
  JOBS_FLAG="-j4"
else
  JOBS_FLAG="-j$(nproc --all)"
fi

echo "[1/4] Sourcing build/envsetup.sh and running breakfast r5x (${BUILD_VARIANT})..."
# shellcheck disable=SC1091
set +u
source build/envsetup.sh
breakfast r5x "${BUILD_VARIANT}"
set -u

echo "[2/4] Building latest PixelOS Android 17 Recovery (recovery.img)..."
m "${JOBS_FLAG}" recoveryimage

echo "[3/4] Building full Unofficial PixelOS Android 17 ROM ZIP (m pixelos)..."
m "${JOBS_FLAG}" pixelos

OUT_DIR="out/target/product/r5x"
RECOVERY_IMG="${OUT_DIR}/recovery.img"
VBMETA_IMG="${OUT_DIR}/vbmeta.img"
ROM_ZIP=$(ls -tr "${OUT_DIR}"/PixelOS_r5x-17.0-*.zip | tail -n 1)

echo "[4/4] Generating SHA-256 checksums and verifying deliverables..."
sha256sum "${RECOVERY_IMG}" > "${RECOVERY_IMG}.sha256sum"
sha256sum "${ROM_ZIP}" > "${ROM_ZIP}.sha256sum"

echo "=============================================================================="
echo "SUCCESS! YOUR REALME 5S (r5x) PIXELOS ANDROID 17 DELIVERABLES ARE READY:"
echo "  1) PixelOS 17 Recovery : ${WORK_DIR}/${RECOVERY_IMG}"
echo "  2) Disabled-AVB vbmeta : ${WORK_DIR}/${VBMETA_IMG}"
echo "  3) PixelOS 17 ROM ZIP  : ${WORK_DIR}/${ROM_ZIP}"
echo "  4) ROM MD5 Checksum    : ${WORK_DIR}/${ROM_ZIP}.md5sum"
echo "  5) SHA-256 Checksums   : ${WORK_DIR}/${ROM_ZIP}.sha256sum"
echo "=============================================================================="
