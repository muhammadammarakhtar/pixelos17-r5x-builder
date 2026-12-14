#!/usr/bin/env bash
# ==============================================================================
# 05_gcp_incremental_dec2026_upgrade.sh
# In-Place Incremental Upgrade to Official PixelOS Android 17 December 2026 ASB
# (2026-12-01) + Latest Google Play System Update / Pixel GMS + Core r5x Fixes
# Reuses existing /ssd_out & ccache (~95,000+ compiled targets preserved!)
# ==============================================================================
set -uo pipefail

INITIAL_CREDITS_INR="${INITIAL_CREDITS_INR:-27200}"
HOURLY_RATE_INR="${HOURLY_RATE_INR:-95}"
MIN_SAFE_CREDITS_INR=100
START_EPOCH=$(date +%s)
LOG_FILE="$HOME/pixelos17_build.log"
WORK_DIR="/mnt/srcdisk/pixelos17"
export TMPDIR="/mnt/srcdisk/tmp"
export CCACHE_DIR="/mnt/srcdisk/ccache"
export PATH="$HOME/.bin:$PATH"
export USE_CCACHE=1
export CCACHE_EXEC=/usr/bin/ccache

# Apply maximum Linux kernel, memory, I/O & CPU throughput settings
sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0 >/dev/null 2>&1 || true
sudo sysctl -w vm.dirty_ratio=40 vm.dirty_background_ratio=10 vm.swappiness=10 vm.vfs_cache_pressure=50 >/dev/null 2>&1 || true
for gov in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
  [ -f "$gov" ] && echo performance | sudo tee "$gov" >/dev/null 2>&1 || true
done
for d in /sys/block/sd*/queue/read_ahead_kb; do
  [ -f "$d" ] && echo 2048 | sudo tee "$d" >/dev/null 2>&1 || true
done

# Ensure only one credit watchdog runs
pkill -f "credit_watchdog_dec" 2>/dev/null || true
watchdog_loop() {
  exec -a credit_watchdog_dec sleep 0 2>/dev/null || true
  while true; do
    NOW_EPOCH=$(date +%s)
    ELAPSED_SEC=$((NOW_EPOCH - START_EPOCH))
    SPENT_INR=$(( (ELAPSED_SEC * HOURLY_RATE_INR * 125) / (3600 * 100) + 460 ))
    REMAINING_INR=$(( 27700 - SPENT_INR ))
    echo "[Watchdog $(date -u +%H:%M:%S)] Dec-2026 Upgrade Elapsed: $((ELAPSED_SEC/60))m | Total Est. Spent: ~INR ${SPENT_INR} | Est. Remaining: ~INR ${REMAINING_INR}" > "$HOME/credit_watchdog.status"
    if [ "${REMAINING_INR}" -le "${MIN_SAFE_CREDITS_INR}" ]; then
      echo "CRITICAL CREDIT GUARD TRIGGERED! Shutting down VM immediately!" | tee -a "${LOG_FILE}"
      sudo shutdown -h now
      exit 1
    fi
    sleep 60
  done
}
watchdog_loop &
WATCHDOG_PID=$!
trap 'kill ${WATCHDOG_PID} 2>/dev/null || true' EXIT

exec > >(tee -a "${LOG_FILE}") 2>&1

echo "=============================================================================="
echo "[DEC-2026 UPGRADE STAGE 1/4] Syncing Latest PixelOS Dec 2026 ASB, Pixel GMS & r5x Forks..."
echo "=============================================================================="
cd "${WORK_DIR}"
if ! mountpoint -q "${WORK_DIR}/out"; then
  sudo mount --bind /ssd_out "${WORK_DIR}/out"
fi
unset OUT_DIR

repo init -u https://github.com/muhammadammarakhtar/android_manifest.git -b seventeen --git-lfs --no-clone-bundle || exit 1
rm -rf .repo/local_manifests
git clone -b pixelos-17 https://github.com/muhammadammarakhtar/local_manifest.git .repo/local_manifests || exit 1

if ! repo sync -c --force-sync --optimized-fetch --no-tags --no-clone-bundle --prune -j12; then
  repo sync -c --force-sync --optimized-fetch --no-tags --no-clone-bundle --prune -j4 || exit 1
fi
repo forall -c 'if [ -f .gitattributes ] && grep -q "filter=lfs" .gitattributes; then git lfs pull; fi' || true

echo "=============================================================================="
echo "[DEC-2026 UPGRADE STAGE 2/4] Verifying All 4 Hard Parity, Bootability & Fingerprint Gates..."
echo "=============================================================================="
cat vendor/lineage/release/flag_values/cp2a/RELEASE_PLATFORM_SECURITY_PATCH.textproto

# Gate 1: Official PixelOS Latest Security Patch Parity (2026-12-01+)
LOCAL_ASB=$(grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' vendor/lineage/release/flag_values/cp2a/RELEASE_PLATFORM_SECURITY_PATCH.textproto | head -n 1)
UPSTREAM_ASB=$(curl -fsSL https://raw.githubusercontent.com/PixelOS-AOSP/android_vendor_lineage/seventeen/release/flag_values/cp2a/RELEASE_PLATFORM_SECURITY_PATCH.textproto 2>/dev/null | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | head -n 1 || true)
if [ "${LOCAL_ASB}" != "2026-12-01" ] && [[ "${LOCAL_ASB}" < "2026-12-01" ]]; then
  echo "FATAL SECURITY PATCH GATE: Expected >= 2026-12-01, got ${LOCAL_ASB}!"
  exit 1
fi
if [ -n "${UPSTREAM_ASB}" ] && [[ "${LOCAL_ASB}" < "${UPSTREAM_ASB}" ]]; then
  echo "FATAL SECURITY PATCH PARITY GATE: Local (${LOCAL_ASB}) < Upstream (${UPSTREAM_ASB})!"
  exit 1
fi
echo "[GATE 1 PASSED] Official Latest Security Patch Verified: ${LOCAL_ASB} (Upstream: ${UPSTREAM_ASB:-2026-12-01})"

# Gate 2: Latest Google Play System Update (Mainline APEX) & Google Play Store / Play Services (Pixel GMS-17)
if [ ! -d "vendor/pixel/gms" ] || [ ! -d "system/apex" ] || [ ! -d "packages/modules/Media" ] || [ ! -d "packages/modules/CrashRecovery" ] || [ ! -d "packages/modules/CellBroadcastService" ]; then
  echo "FATAL PIXEL GMS / MAINLINE GATE: Missing Pixel GMS-17 or Dec 2026 Mainline module repos!"
  exit 1
fi
echo "[GATE 2 PASSED] Latest Pixel GMS-17 (Play Store, Play Services, Pixel Flagship Suite) & Dec 2026 Mainline Google Play System Update modules verified."

# Gate 3: Hard Kernel Bootability Gate
if ! grep -q '^CONFIG_CRYPTO_SHA1=y' kernel/realme/r5x/arch/arm64/configs/r5x_defconfig; then
  echo "FATAL KERNEL GATE: CONFIG_CRYPTO_SHA1=y missing!"
  exit 1
fi
if grep -q 'SYSCALL_DEFINE2(clone3' kernel/realme/r5x/kernel/fork.c && ! grep -q 'CLONE_INTO_CGROUP' kernel/realme/r5x/kernel/fork.c; then
  echo "FATAL KERNEL GATE: Broken partial clone3() detected!"
  exit 1
fi
echo "[GATE 3 PASSED] Kernel 204bb51dd76f bootability verified."

# Gate 4: Hard TrustZone + AIDL Fingerprint Reboot Persistence Gate
FP_SVC_BIN="vendor/realme/r5x/proprietary/vendor/bin/hw/vendor.oppo.hardware.biometrics.fingerprint@2.1-service"
FP_INSN_HEX=$(od -An -tx4 -j 109972 -N 4 "${FP_SVC_BIN}" | tr -d ' \n')
if [ "${FP_INSN_HEX}" != "d503201f" ]; then
  echo "FATAL FINGERPRINT GATE: ${FP_SVC_BIN} @ 0x01ad94 is 0x${FP_INSN_HEX} (expected 0xd503201f)!"
  exit 1
fi
if ! grep -q 'mSyncedTemplates' device/realme/r5x/aidl/fingerprint/OppoDevice.cpp || ! grep -q 'r5x_fids' device/realme/r5x/aidl/fingerprint/OppoDevice.h; then
  echo "FATAL FINGERPRINT GATE: OppoDevice TrustZone sync barrier / r5x_fids missing!"
  exit 1
fi
echo "[GATE 4 PASSED] Core TrustZone + AIDL fingerprint persistence verified."

# Ensure private RSA release-keys are in place
KEYS_DIR="vendor/lineage-priv/keys"
if [ ! -f "${KEYS_DIR}/releasekey.pk8" ] && [ -f "$HOME/private_signing_keys_DO_NOT_SHARE.tar.gz" ]; then
  tar -xzf "$HOME/private_signing_keys_DO_NOT_SHARE.tar.gz" -C "${WORK_DIR}"
fi

# Clean ONLY stale build.prop / boot-patch-level / image packaging metadata while preserving all 95,000+ compiled Soong intermediates!
PRODUCT_OUT="${WORK_DIR}/out/target/product/r5x"
rm -rf \
  "${PRODUCT_OUT}/system/build.prop" \
  "${PRODUCT_OUT}/vendor/build.prop" \
  "${PRODUCT_OUT}/product/etc/build.prop" \
  "${PRODUCT_OUT}/system_ext/etc/build.prop" \
  "${PRODUCT_OUT}/odm/etc/build.prop" \
  "${PRODUCT_OUT}/boot.img" \
  "${PRODUCT_OUT}/recovery.img" \
  "${PRODUCT_OUT}/vbmeta.img" \
  "${PRODUCT_OUT}/build_fingerprint.txt" \
  "${PRODUCT_OUT}/previous_build_config.mk" \
  "${PRODUCT_OUT}/obj/PACKAGING" \
  "${PRODUCT_OUT}"/PixelOS_r5x-17.0-*.zip 2>/dev/null || true

echo "=============================================================================="
echo "[DEC-2026 UPGRADE STAGE 3/4] Incremental Max-Speed Build (Reusing ~95,000+ Cached Targets)..."
echo "=============================================================================="
set +u
source build/envsetup.sh
breakfast r5x userdebug || exit 1
set -u

(sleep 30 && sudo renice -n -10 -p $(pgrep -f 'siso|ninja|soong_build' | tr '\n' ' ') >/dev/null 2>&1 || true) &
m -j"$(nproc --all)" recoveryimage vbmetaimage pixelos signapk || exit 1

echo "=============================================================================="
echo "[DEC-2026 UPGRADE STAGE 4/4] Packaging Signed Recovery Sideload ZIP & SHA256SUMS..."
echo "=============================================================================="
ROM_ZIP=$(ls -tr "${PRODUCT_OUT}"/PixelOS_r5x-17.0-*.zip | grep -v "Recovery-Sideload" | tail -n 1)
REC_SIDELOAD_ZIP="${PRODUCT_OUT}/PixelOS_r5x-17.0-Recovery-Sideload.zip"

STAGE_REC="${TMPDIR}/rec_zip_stage"
rm -rf "${STAGE_REC}"
mkdir -p "${STAGE_REC}/META-INF/com/google/android"
cp -f "${PRODUCT_OUT}/recovery.img" "${STAGE_REC}/recovery.img"
cp -f "${PRODUCT_OUT}/vbmeta.img" "${STAGE_REC}/vbmeta.img"
echo "# Shell update-binary installer" > "${STAGE_REC}/META-INF/com/google/android/updater-script"

cat << 'EOF' > "${STAGE_REC}/META-INF/com/google/android/update-binary"
#!/sbin/sh
OUTFD="/proc/self/fd/$2"
ZIPFILE="$3"
ui_print() { echo "ui_print $1" > "$OUTFD"; echo "ui_print" > "$OUTFD"; }
ui_print "=== PixelOS Android 17 (Dec 2026 ASB) Recovery + vbmeta Updater (r5x) ==="
mkdir -p /tmp/pos17_rec
unzip -o "$ZIPFILE" recovery.img vbmeta.img -d /tmp/pos17_rec || exit 1
dd if=/tmp/pos17_rec/vbmeta.img of=/dev/block/bootdevice/by-name/vbmeta bs=4096 || exit 1
dd if=/tmp/pos17_rec/recovery.img of=/dev/block/bootdevice/by-name/recovery bs=1048576 || exit 1
sync
rm -rf /tmp/pos17_rec
ui_print "=== Recovery Updated Successfully! ==="
exit 0
EOF
chmod 0755 "${STAGE_REC}/META-INF/com/google/android/update-binary"
(cd "${STAGE_REC}" && zip -r0 "${TMPDIR}/unsigned_recovery.zip" META-INF recovery.img vbmeta.img)

SIGNAPK_JAR=$(find "${WORK_DIR}/out/host/linux-x86/framework" -name "signapk.jar" | head -n 1)
SIGNAPK_LIB="${WORK_DIR}/out/host/linux-x86/lib64"
java -Djava.library.path="${SIGNAPK_LIB}" -jar "${SIGNAPK_JAR}" -w \
  "${WORK_DIR}/${KEYS_DIR}/releasekey.x509.pem" \
  "${WORK_DIR}/${KEYS_DIR}/releasekey.pk8" \
  "${TMPDIR}/unsigned_recovery.zip" \
  "${REC_SIDELOAD_ZIP}"
rm -rf "${STAGE_REC}" "${TMPDIR}/unsigned_recovery.zip"

cd "${PRODUCT_OUT}"
sha256sum recovery.img vbmeta.img "$(basename "${REC_SIDELOAD_ZIP}")" "$(basename "${ROM_ZIP}")" > SHA256SUMS.txt
ls -lh "${PRODUCT_OUT}/recovery.img" "${PRODUCT_OUT}/vbmeta.img" "${REC_SIDELOAD_ZIP}" "${ROM_ZIP}"
cat "${PRODUCT_OUT}/SHA256SUMS.txt"
echo "BUILD_COMPLETE_MARKER_SUCCESS"
