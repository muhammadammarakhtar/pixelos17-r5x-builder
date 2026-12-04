#!/usr/bin/env bash
# ==============================================================================
# 01_setup_linux_build_env.sh
# Sets up Ubuntu 22.04 / 24.04 LTS from scratch to compile PixelOS Android 17
# ==============================================================================
set -euo pipefail

echo "[1/5] Updating APT and installing required AOSP/PixelOS build packages..."
sudo apt-get update
sudo apt-get install -y \
  bc bison build-essential ccache curl flex g++-multilib gcc-multilib \
  git git-lfs gnupg gperf imagemagick lib32readline-dev lib32z1-dev \
  libelf-dev liblz4-tool libsdl1.2-dev libssl-dev libxml2 libxml2-utils \
  lzop pngcrush rsync schedtool squashfs-tools xsltproc zip zlib1g-dev \
  python3 python3-pip python-is-python3 openjdk-21-jdk unzip wget \
  adb fastboot

# Install libncurses5 / libtinfo5 compatibility (Ubuntu 24.04 uses t64 packages; fetch legacy if needed)
if ! dpkg -s libncurses5 >/dev/null 2>&1; then
  echo "[Info] Installing legacy libncurses5 & libtinfo5 for older prebuilt host tools..."
  wget -q http://archive.ubuntu.com/ubuntu/pool/universe/n/ncurses/libtinfo5_6.3-2ubuntu0.1_amd64.deb -O /tmp/libtinfo5.deb
  wget -q http://archive.ubuntu.com/ubuntu/pool/universe/n/ncurses/libncurses5_6.3-2ubuntu0.1_amd64.deb -O /tmp/libncurses5.deb
  sudo dpkg -i /tmp/libtinfo5.deb /tmp/libncurses5.deb || sudo apt-get install -f -y
  rm -f /tmp/libtinfo5.deb /tmp/libncurses5.deb
fi

echo "[2/5] Initializing Git LFS..."
git lfs install

echo "[3/5] Installing Google 'repo' launcher into ~/.bin/repo..."
mkdir -p ~/.bin
curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo > ~/.bin/repo
chmod a+x ~/.bin/repo
if ! grep -q 'HOME/.bin' ~/.bashrc; then
  echo 'export PATH="$HOME/.bin:$PATH"' >> ~/.bashrc
fi
export PATH="$HOME/.bin:$PATH"

echo "[4/5] Checking RAM and configuring 64GB swapfile if physical RAM < 48GB..."
TOTAL_RAM_GB=$(awk '/MemTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo)
echo "Detected physical RAM: ${TOTAL_RAM_GB} GB"
if [ "${TOTAL_RAM_GB}" -lt 48 ] && [ ! -f /swapfile_aosp ]; then
  echo "[Info] Creating 64GB /swapfile_aosp to prevent OOM kills during Soong/Rust/R8..."
  sudo fallocate -l 64G /swapfile_aosp || sudo dd if=/dev/zero of=/swapfile_aosp bs=1G count=64 status=progress
  sudo chmod 600 /swapfile_aosp
  sudo mkswap /swapfile_aosp
  sudo swapon /swapfile_aosp
  if ! grep -q '/swapfile_aosp' /etc/fstab; then
    echo '/swapfile_aosp none swap sw 0 0' | sudo tee -a /etc/fstab
  fi
fi

echo "[5/5] Ensuring Git identity is configured..."
if ! git config --global user.name >/dev/null 2>&1; then
  git config --global user.name "Muhammad Ammar"
fi
if ! git config --global user.email >/dev/null 2>&1; then
  git config --global user.email "mdammarakhtar158@gmail.com"
fi
git config --global color.ui true
git config --global trailer.changeid.key "Change-Id"

echo "Environment setup complete! Run 02_sync_pixelos17_r5x.sh next."
