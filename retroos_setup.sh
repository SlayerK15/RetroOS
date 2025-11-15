#!/usr/bin/env bash
# retroos_setup.sh - Automates RetroOS build environment setup for LineageOS 20.0
# This script installs dependencies, fetches the LineageOS source tree, and prepares
# placeholder directories for device-specific files. Fill in the TODOs after running it.

set -euo pipefail

########################################
# Validate mandatory environment variables
########################################
if [[ -z "${DEVICE_CODENAME:-}" ]]; then
  echo "[ERROR] DEVICE_CODENAME is not set. Example: export DEVICE_CODENAME=amar_row_lte"
  exit 1
fi

if [[ -z "${PATH_TO_STOCK_DUMP:-}" ]]; then
  echo "[ERROR] PATH_TO_STOCK_DUMP is not set. Example: export PATH_TO_STOCK_DUMP=/absolute/path/to/dump"
  exit 1
fi

if [[ -z "${PATH_TO_STOCK_BOOT_IMG:-}" ]]; then
  echo "[ERROR] PATH_TO_STOCK_BOOT_IMG is not set. Example: export PATH_TO_STOCK_BOOT_IMG=/absolute/path/to/boot.img"
  exit 1
fi

########################################
# Basic variables and helper paths
########################################
WORKDIR="${HOME}/retroos"
REPO_URL="https://github.com/LineageOS/android.git"
REPO_BRANCH="lineage-20.0"
JOBS="$(nproc)"

mkdir -p "${WORKDIR}"

########################################
# Install required packages
########################################
echo "[INFO] Installing Android build dependencies via apt..."
sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
  adb \
  autoconf \
  bc \
  bison \
  build-essential \
  ccache \
  curl \
  flex \
  g++-multilib \
  gcc-multilib \
  git \
  git-lfs \
  gnupg \
  gperf \
  imagemagick \
  lib32ncurses5-dev \
  lib32readline-dev \
  lib32z1-dev \
  libc6-dev-i386 \
  libgl1-mesa-dev \
  liblz4-tool \
  libncurses5 \
  libncurses5-dev \
  libsdl1.2-dev \
  libssl-dev \
  libtinfo5 \
  libxml2 \
  libxml2-utils \
  lzop \
  openjdk-11-jdk \
  pngcrush \
  python-is-python3 \
  python3 \
  python3-pip \
  rsync \
  schedtool \
  squashfs-tools \
  unzip \
  wget \
  xsltproc \
  zip \
  zlib1g-dev

echo "[INFO] Ensuring repo tool is available..."
if ! command -v repo >/dev/null 2>&1; then
  TMP_REPO="/tmp/repo-$(date +%s)"
  curl -o "${TMP_REPO}" https://storage.googleapis.com/git-repo-downloads/repo
  chmod +x "${TMP_REPO}"
  sudo mv "${TMP_REPO}" /usr/local/bin/repo
fi

########################################
# Initialize the LineageOS source tree
########################################
echo "[INFO] Preparing workspace at ${WORKDIR}"
cd "${WORKDIR}"

if [[ ! -d ".repo" ]]; then
  echo "[INFO] Running repo init for ${REPO_BRANCH}"
  repo init -u "${REPO_URL}" -b "${REPO_BRANCH}"
else
  echo "[INFO] Existing repo detected. Skipping repo init."
fi

echo "[INFO] Syncing LineageOS sources (this can take a while)..."
repo sync -c --force-sync --no-clone-bundle --no-tags -j"${JOBS}"

########################################
# Prepare device, vendor, and kernel directories
########################################
DEVICE_DIR="device/lenovo/${DEVICE_CODENAME}"
VENDOR_DIR="vendor/lenovo/${DEVICE_CODENAME}"
KERNEL_DIR="kernel/lenovo/${DEVICE_CODENAME}"

mkdir -p "${DEVICE_DIR}" "${VENDOR_DIR}" "${KERNEL_DIR}"
mkdir -p "${DEVICE_DIR}/prebuilt"

########################################
# Create placeholder instructions for the device tree
########################################
echo "[INFO] Writing RetroOS TODOs inside ${DEVICE_DIR}"
cat <<EOF > "${DEVICE_DIR}/README.retroos"
RetroOS device tree placeholder for Lenovo ${DEVICE_CODENAME}
=============================================================

1. Copy your fully working LineageOS/RetroOS device tree into this directory.
   - Include AndroidProducts.mk, BoardConfig.mk, device.mk, lineage_${DEVICE_CODENAME}.mk, etc.
   - Ensure any proprietary extraction scripts (extract-files.sh, proprietary-files.txt) live here.
2. Drop the RetroOS overlay/branding hooks where appropriate (see retroos_branding.todo).
3. Once populated, remove this README to avoid build issues.
EOF

cat <<EOF > "${DEVICE_DIR}/retroos_branding.todo"
RetroOS Branding TODOs
----------------------
- Add a PRODUCT_PROPERTY_OVERRIDES block to expose RetroOS props, e.g.:
    PRODUCT_PROPERTY_OVERRIDES += \\
        ro.retroos.name=RetroOS \\
        ro.retroos.version=${REPO_BRANCH}
- Add a PRODUCT_SYSTEM_PROPERTIES override or overlay XML to surface RetroOS strings.
- Example sed command to append branding to your device.mk once it exists:
    sed -i '$ a\\PRODUCT_SYSTEM_PROPERTIES += ro.retroos.name=RetroOS' device/lenovo/${DEVICE_CODENAME}/device.mk
- Ensure RetroOS build fingerprint/commentary updates do not break SafetyNet; keep stock values where needed.
EOF

########################################
# Copy stock boot image into prebuilt directory if available
########################################
if [[ -f "${PATH_TO_STOCK_BOOT_IMG}" ]]; then
  echo "[INFO] Copying stock boot image to ${DEVICE_DIR}/prebuilt/boot-stock.img"
  cp "${PATH_TO_STOCK_BOOT_IMG}" "${DEVICE_DIR}/prebuilt/boot-stock.img"
else
  echo "[WARN] PATH_TO_STOCK_BOOT_IMG does not point to a file. Copy it manually to ${DEVICE_DIR}/prebuilt/boot-stock.img"
fi

########################################
# Proprietary blob extraction reminders
########################################
cat <<EOF > "${VENDOR_DIR}/README.retroos"
Proprietary Blobs TODO
======================

1. Make sure PATH_TO_STOCK_DUMP points to your TWRP/stock dump.
2. Once your device tree contains extract-files.sh, run:
     cd ${WORKDIR}/${DEVICE_DIR}
     ./extract-files.sh --kANG ${PATH_TO_STOCK_DUMP}
3. Generated vendor blobs should appear under vendor/lenovo/${DEVICE_CODENAME}/proprietary.
4. Re-run the script whenever blobs or dump paths change.
EOF

########################################
# Minimal RetroOS branding overlay (non-invasive)
########################################
RETRO_VENDOR_DIR="vendor/retroos"
mkdir -p "${RETRO_VENDOR_DIR}"
cat <<'EOF' > "${RETRO_VENDOR_DIR}/retroos.mk"
# RetroOS global branding overlay.
# Include this makefile from your device or product definition to expose RetroOS props.
PRODUCT_SYSTEM_PROPERTIES += \
    ro.retroos.name=RetroOS \
    ro.retroos.version=$(get_build_var LINEAGE_VERSION 2>/dev/null || echo "lineage-20.0")
EOF

cat <<'EOF' > "${RETRO_VENDOR_DIR}/README.txt"
To enable RetroOS branding globally, add the following line to your device or product makefile:

    include vendor/retroos/retroos.mk

This keeps branding optional and avoids breaking the default LineageOS configuration.
EOF

########################################
# Print final instructions
########################################
echo "[INFO] RetroOS environment setup complete!"
echo
echo "Next steps:"
echo "  1. Populate ${DEVICE_DIR} with your actual device tree." \
     "Ensure AndroidProducts.mk, extract-files.sh, etc., exist."
echo "  2. Run proprietary extraction scripts once the tree is ready." \
     "Use PATH_TO_STOCK_DUMP=${PATH_TO_STOCK_DUMP}."
echo "  3. Confirm ${DEVICE_DIR}/prebuilt/boot-stock.img contains your stock boot image."
echo
cat <<EOF
Build commands when ready:
  cd ${WORKDIR}
  source build/envsetup.sh
  lunch lineage_${DEVICE_CODENAME}-userdebug
  mka bacon -j${JOBS}
EOF
