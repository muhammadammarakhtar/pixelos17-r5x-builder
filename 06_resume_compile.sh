#!/usr/bin/env bash
set -uo pipefail

# Elapsed already ~36m (~90 INR); continue watchdog from 29490 INR
INITIAL_CREDITS_INR=29490
HOURLY_RATE_INR=95
MIN_SAFE_CREDITS_INR=100
START_EPOCH=$(date +%s)
LOG_FILE="$HOME/pixelos17_build.log"
WORK_DIR="/mnt/srcdisk/pixelos17"

watchdog_loop() {
  while true; do
    NOW_EPOCH=$(date +%s)
    ELAPSED_SEC=$((NOW_EPOCH - START_EPOCH))
    SPENT_INR=$(( (ELAPSED_SEC * HOURLY_RATE_INR * 125) / (3600 * 100) + 5 ))
    REMAINING_INR=$(( INITIAL_CREDITS_INR - SPENT_INR ))
    echo "[Watchdog $(date -u +%H:%M:%S)] Compile Elapsed: $((ELAPSED_SEC/60))m | Est. Total Remaining: ~INR ${REMAINING_INR}" > "$HOME/credit_watchdog.status"
    if [ "${REMAINING_INR}" -le "${MIN_SAFE_CREDITS_INR}" ]; then
      echo "CRITICAL CREDIT GUARD TRIGGERED! Halting immediately!" | tee -a "${LOG_FILE}"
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

export PATH="$HOME/.bin:$PATH"
export TMPDIR="/mnt/srcdisk/tmp"
export CCACHE_DIR="/mnt/srcdisk/ccache"
export USE_CCACHE=1
export CCACHE_EXEC=/usr/bin/ccache
unset OUT_DIR

cd "${WORK_DIR}"

echo "=============================================================================="
echo "[VERIFICATION] Checking Security Patch (2026-11-01) & Private Keys..."
echo "=============================================================================="
cat vendor/lineage/release/flag_values/cp2a/RELEASE_PLATFORM_SECURITY_PATCH.textproto
ls -la vendor/lineage-priv/keys/releasekey.*

echo "=============================================================================="
echo "[STAGE 5/7] Compiling PixelOS Android 17 Recovery (recovery.img + vbmeta.img)..."
echo "=============================================================================="
set +u
source build/envsetup.sh
breakfast r5x userdebug || exit 1
set -u

m -j"$(nproc --all)" recoveryimage vbmetaimage || exit 1

echo "=============================================================================="
echo "[STAGE 6/7] Compiling Full Unofficial PixelOS Android 17 ROM ZIP (m pixelos)..."
echo "=============================================================================="
m -j"$(nproc --all)" pixelos signapk || exit 1

echo "=============================================================================="
echo "[STAGE 7/7] Packaging Signed ADB-Sideloadable Recovery ZIP + Checksums..."
echo "=============================================================================="
PRODUCT_OUT="${WORK_DIR}/out/target/product/r5x"
ROM_ZIP=$(ls -tr "${PRODUCT_OUT}"/PixelOS_r5x-17.0-*.zip | grep -v "Recovery-Sideload" | tail -n 1)
REC_SIDELOAD_ZIP="${PRODUCT_OUT}/PixelOS_r5x-17.0-Recovery-Sideload.zip"

STAGE_REC="/mnt/srcdisk/rec_zip_stage"
rm -rf "${STAGE_REC}"
mkdir -p "${STAGE_REC}/META-INF/com/google/android"
cp -f "${PRODUCT_OUT}/recovery.img" "${STAGE_REC}/recovery.img"
cp -f "${PRODUCT_OUT}/vbmeta.img" "${STAGE_REC}/vbmeta.img"

cat << 'EOF' > "${STAGE_REC}/META-INF/com/google/android/updater-script"
# Dummy file; actual installation handled by shell update-binary
EOF

cat << 'EOF' > "${STAGE_REC}/META-INF/com/google/android/update-binary"
#!/sbin/sh
OUTFD="/proc/self/fd/$2"
ZIPFILE="$3"

ui_print() {
  echo "ui_print $1" > "$OUTFD"
  echo "ui_print" > "$OUTFD"
}

ui_print "=============================================="
ui_print " PixelOS Android 17 Recovery + vbmeta Updater "
ui_print " Device: Realme 5 Series (RMX1925 / r5x)      "
ui_print " Security Patch Base: 2026-11-01              "
ui_print "=============================================="

DEV=$(getprop ro.product.device)
case "$DEV" in
  r5x|RMX1911|RMX1925|RMX1927|RMX2030|realme_trinket|"")
    ;;
  *)
    ui_print "ERROR: Wrong device ($DEV). Expected r5x / RMX1925!"
    exit 1
    ;;
esac

mkdir -p /tmp/pos17_rec
unzip -o "$ZIPFILE" recovery.img vbmeta.img -d /tmp/pos17_rec || exit 1

REC_BLOCK="/dev/block/bootdevice/by-name/recovery"
VBM_BLOCK="/dev/block/bootdevice/by-name/vbmeta"

if [ ! -e "$REC_BLOCK" ]; then
  REC_BLOCK=$(find /dev/block -name recovery | head -n 1)
fi
if [ ! -e "$VBM_BLOCK" ]; then
  VBM_BLOCK=$(find /dev/block -name vbmeta | head -n 1)
fi

ui_print "-> Flashing disabled-verity vbmeta.img..."
dd if=/tmp/pos17_rec/vbmeta.img of="$VBM_BLOCK" bs=4096 || exit 1

ui_print "-> Flashing PixelOS Android 17 recovery.img..."
dd if=/tmp/pos17_rec/recovery.img of="$REC_BLOCK" bs=1048576 || exit 1
sync

rm -rf /tmp/pos17_rec
ui_print "-> SUCCESS! Reboot to Recovery now to clean-flash PixelOS 17!"
exit 0
EOF
chmod 0755 "${STAGE_REC}/META-INF/com/google/android/update-binary"

(cd "${STAGE_REC}" && zip -r0 /mnt/srcdisk/unsigned_recovery.zip META-INF recovery.img vbmeta.img)

SIGNAPK_JAR=$(find "${WORK_DIR}/out/host/linux-x86/framework" -name "signapk.jar" | head -n 1)
SIGNAPK_LIB="${WORK_DIR}/out/host/linux-x86/lib64"
if [ -n "${SIGNAPK_JAR}" ] && [ -f "${WORK_DIR}/vendor/lineage-priv/keys/releasekey.x509.pem" ]; then
  java -Djava.library.path="${SIGNAPK_LIB}" -jar "${SIGNAPK_JAR}" -w \
    "${WORK_DIR}/vendor/lineage-priv/keys/releasekey.x509.pem" \
    "${WORK_DIR}/vendor/lineage-priv/keys/releasekey.pk8" \
    /mnt/srcdisk/unsigned_recovery.zip \
    "${REC_SIDELOAD_ZIP}"
else
  cp -f /mnt/srcdisk/unsigned_recovery.zip "${REC_SIDELOAD_ZIP}"
fi
rm -rf "${STAGE_REC}" /mnt/srcdisk/unsigned_recovery.zip

cd "${PRODUCT_OUT}"
sha256sum recovery.img vbmeta.img "$(basename "${REC_SIDELOAD_ZIP}")" "$(basename "${ROM_ZIP}")" > SHA256SUMS.txt

echo "=============================================================================="
echo "ALL BUILDS SUCCEEDED 100%!"
ls -lh "${PRODUCT_OUT}/recovery.img" "${PRODUCT_OUT}/vbmeta.img" "${REC_SIDELOAD_ZIP}" "${ROM_ZIP}"
cat "${PRODUCT_OUT}/SHA256SUMS.txt"
cat "$HOME/credit_watchdog.status" || true
echo "BUILD_COMPLETE_MARKER_SUCCESS"
echo "=============================================================================="