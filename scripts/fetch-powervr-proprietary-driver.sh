#!/usr/bin/env bash
set -euo pipefail

# ACT:baixa_driver_proprietario | TGT:PowerVR_BXM-4-64_pvrsrvkm_vendor | DOC:../docs/powervr-proprietary-driver.md

PKG_NAME="xserver-xorg-img-bxm_1.21.1-2_arm64.deb"
PKG_URL="https://raw.githubusercontent.com/orangepi-xunlong/rk-rootfs-build/sun60iw2_packages/xserver_trixie/${PKG_NAME}"
EXPECTED_SHA256="83c465d176cc62d856c202ceb6d7d53015652e9ae141131df6568b94045719de"
DEST_DIR="${1:-.}"

TMP_FILE="$(mktemp)"
trap 'rm -f "$TMP_FILE"' EXIT

echo "Downloading ${PKG_NAME} from orangepi-xunlong/rk-rootfs-build (sun60iw2_packages)..."
curl -fL --retry 3 -o "$TMP_FILE" "$PKG_URL"

ACTUAL_SHA256="$(sha256sum "$TMP_FILE" | awk '{print $1}')"
if [ "$ACTUAL_SHA256" != "$EXPECTED_SHA256" ]; then
    echo "ERROR: SHA256 mismatch!" >&2
    echo "  Expected: $EXPECTED_SHA256" >&2
    echo "  Actual:   $ACTUAL_SHA256" >&2
    exit 1
fi

echo "SHA256 verified OK: $ACTUAL_SHA256"
mkdir -p "$DEST_DIR"
install -m 0644 "$TMP_FILE" "$DEST_DIR/$PKG_NAME"
echo "Saved to ${DEST_DIR}/${PKG_NAME}"
echo "Next: dpkg -i ${DEST_DIR}/${PKG_NAME} ; then install the missing deps and ICD manifest — see ../docs/powervr-proprietary-driver.md"
