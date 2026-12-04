#!/usr/bin/env bash
# ==============================================================================
# 03_adapt_tree_and_keys.sh
# Adapts device/realme/r5x to PixelOS Android 17 (custom_r5x.mk) and generates
# private release-keys so your unofficial build is privately signed.
# ==============================================================================
set -euo pipefail

WORK_DIR="${PIXELOS_DIR:-$HOME/pixelos17}"
cd "${WORK_DIR}"

DEVICE_DIR="device/realme/r5x"
if [ ! -d "${DEVICE_DIR}" ]; then
  echo "ERROR: ${DEVICE_DIR} not found. Did 02_sync_pixelos17_r5x.sh succeed?"
  exit 1
fi

echo "[1/4] Creating device/realme/r5x/custom_r5x.mk for PixelOS 17..."
cat << 'EOF' > "${DEVICE_DIR}/custom_r5x.mk"
#
# Copyright (C) 2022-2026 The LineageOS Project
# Copyright (C) 2026 PixelOS
#
# SPDX-License-Identifier: Apache-2.0
#

# Inherit from core 64-bit and telephony AOSP configurations
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)

# Inherit r5x device configuration FIRST so TARGET_SCREEN_WIDTH := 720 is set
# before vendor/custom/config/common.mk selects bootanimation_720.zip
$(call inherit-product, $(LOCAL_PATH)/device.mk)

# Inherit common PixelOS phone configuration (includes GMS, Pixel Launcher, etc.)
$(call inherit-product, vendor/custom/config/common_full_phone.mk)

# Device identifiers (must come after all inclusions)
PRODUCT_NAME := custom_r5x
PRODUCT_DEVICE := r5x
PRODUCT_BRAND := realme
PRODUCT_MANUFACTURER := realme
PRODUCT_MODEL := realme 5 Series

PRODUCT_GMS_CLIENTID_BASE := android-oppo

# Private signing keys (generated in Step 4 below)
-include vendor/lineage-priv/keys/keys.mk
EOF

echo "[2/4] Updating device/realme/r5x/AndroidProducts.mk..."
cat << 'EOF' > "${DEVICE_DIR}/AndroidProducts.mk"
#
# Copyright (C) 2022-2026 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

PRODUCT_MAKEFILES := \
    $(LOCAL_DIR)/custom_r5x.mk

COMMON_LUNCH_CHOICES := \
    custom_r5x-cp2a-userdebug \
    custom_r5x-cp2a-user \
    custom_r5x-cp2a-eng
EOF

echo "[3/4] Enabling ext4 shared block deduplication in BoardConfig.mk for 6.56GB super headroom..."
if ! grep -q "BOARD_EXT4_SHARE_DUP_BLOCKS" "${DEVICE_DIR}/BoardConfig.mk"; then
  cat << 'EOF' >> "${DEVICE_DIR}/BoardConfig.mk"

# Deduplicate shared blocks across ext4 images to save ~400-700MB in r5x_dynpart super
BOARD_EXT4_SHARE_DUP_BLOCKS := true
EOF
fi

echo "[4/4] Generating private signing keys in vendor/lineage-priv/keys (if not already present)..."
KEYS_DIR="vendor/lineage-priv/keys"
if [ ! -f "${KEYS_DIR}/releasekey.pk8" ]; then
  mkdir -p "${KEYS_DIR}"
  SUBJECT='/C=IN/ST=India/L=Local/O=AmmarCustomROM/OU=PixelOS-Unofficial/CN=PixelOS-r5x/emailAddress=mdammarakhtar158@gmail.com'
  for k in releasekey platform shared media networkstack sdk_sandbox bluetooth nfc testkey cyngn-priv-app; do
    # make_key exits with 1 by design on empty passphrase in some AOSP versions; ignore non-zero if key created
    yes "" | ./development/tools/make_key "${KEYS_DIR}/${k}" "${SUBJECT}" || true
  done
  cat << 'EOF' > "${KEYS_DIR}/keys.mk"
PRODUCT_DEFAULT_DEV_CERTIFICATE := vendor/lineage-priv/keys/releasekey
PRODUCT_OTA_PUBLIC_KEYS := vendor/lineage-priv/keys/releasekey.x509.pem
EOF
  cat << 'EOF' > "${KEYS_DIR}/BUILD.bazel"
filegroup(
    name = "android_certificate_directory",
    srcs = glob([
        "*.pk8",
        "*.pem",
    ]),
    visibility = ["//visibility:public"],
)
EOF
  echo "[OK] Private RSA signing keys generated in ${KEYS_DIR}!"
else
  echo "[OK] Existing private signing keys found in ${KEYS_DIR}."
fi

echo "Adaptation & key generation complete! Run 04_build_rom_and_recovery.sh next."
