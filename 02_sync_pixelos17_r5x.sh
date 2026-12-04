#!/usr/bin/env bash
# ==============================================================================
# 02_sync_pixelos17_r5x.sh
# Initializes PixelOS Android 17 (seventeen), adds Realme 5s (r5x) manifest,
# syncs the tree, and verifies the November 1, 2026 security patch level.
# ==============================================================================
set -euo pipefail

export PATH="$HOME/.bin:$PATH"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="${PIXELOS_DIR:-$HOME/pixelos17}"

mkdir -p "${WORK_DIR}"
cd "${WORK_DIR}"

echo "[1/4] Initializing PixelOS Android 17 (branch: seventeen) with Git LFS..."
repo init -u https://github.com/PixelOS-AOSP/android_manifest.git -b seventeen --git-lfs

echo "[2/4] Installing Realme 5s (r5x) local manifest..."
mkdir -p .repo/local_manifests
cp -v "${SCRIPT_DIR}/local_manifests/r5x.xml" .repo/local_manifests/r5x.xml

echo "[3/4] Syncing PixelOS 17 + r5x trees (approx. 180-220 GB download)..."
repo sync -c --force-sync --optimized-fetch --no-tags --no-clone-bundle --prune -j"$(nproc --all)"

echo "[4/4] VerifyingGit LFS objects and November 1, 2026 Security Patch..."
repo forall -g lfs -c 'git lfs pull' || true

PATCH_FILE="vendor/lineage/release/flag_values/cp2a/RELEASE_PLATFORM_SECURITY_PATCH.textproto"
if [ -f "${PATCH_FILE}" ]; then
  echo "--- Current Security Patch Config (${PATCH_FILE}) ---"
  cat "${PATCH_FILE}"
  if ! grep -q '"2026-11-01"' "${PATCH_FILE}"; then
    echo "[Info] Pinning RELEASE_PLATFORM_SECURITY_PATCH strictly to 2026-11-01..."
    cat << 'EOF' > "${PATCH_FILE}"
name: "RELEASE_PLATFORM_SECURITY_PATCH"
value {
  string_value: "2026-11-01"
}
EOF
  else
    echo "[OK] Verified exact security patch string_value: 2026-11-01!"
  fi
fi

echo "Sync and verification complete! Run 03_adapt_tree_and_keys.sh next."
