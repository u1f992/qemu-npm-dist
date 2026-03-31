#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
QEMU_SRC="${SCRIPT_DIR}/../qemu"
BUILD_DIR="${SCRIPT_DIR}/build"
INSTALL_DIR="${SCRIPT_DIR}/install"
OUT_DIR="${SCRIPT_DIR}"

# --- Phase 1: Configure ---
mkdir -p "${BUILD_DIR}"
cd "${BUILD_DIR}"

"${QEMU_SRC}/configure" \
    --target-list=x86_64-softmmu \
    --without-default-features \
    --enable-tcg \
    --enable-kvm \
    --enable-slirp \
    --enable-pixman \
    --enable-attr \
    --enable-virtfs \
    --enable-tools \
    --enable-vvfat \
    --disable-docs \
    --prefix="${INSTALL_DIR}"

# --- Phase 2: Build ---
ninja

# --- Phase 3: Install to staging area ---
DESTDIR="" ninja install

# --- Phase 4: Collect artifacts ---

# Binary
mkdir -p "${OUT_DIR}/bin"
cp "${INSTALL_DIR}/bin/qemu-system-x86_64" "${OUT_DIR}/bin/"
cp "${INSTALL_DIR}/bin/qemu-img" "${OUT_DIR}/bin/"

# Firmware
mkdir -p "${OUT_DIR}/share/qemu"
cp "${INSTALL_DIR}/share/qemu/"*.bin "${OUT_DIR}/share/qemu/" 2>/dev/null || true
cp "${INSTALL_DIR}/share/qemu/"*.rom "${OUT_DIR}/share/qemu/" 2>/dev/null || true

# Shared libraries — collect non-standard runtime dependencies
mkdir -p "${OUT_DIR}/lib"

EXCLUDE_LIBS="linux-vdso|ld-linux|libc\.so|libm\.so|libpthread|libdl|librt|libresolv|libnss|libgcc_s"

ldd "${OUT_DIR}/bin/qemu-system-x86_64" | \
    grep "=>" | \
    awk '{print $3}' | \
    grep -v "not found" | \
    grep -vE "${EXCLUDE_LIBS}" | \
    while read -r lib; do
        if [ -n "${lib}" ] && [ -f "${lib}" ]; then
            real_lib=$(readlink -f "${lib}")
            base=$(basename "${real_lib}")
            cp "${real_lib}" "${OUT_DIR}/lib/${base}"
            link_name=$(basename "${lib}")
            if [ "${link_name}" != "${base}" ]; then
                ln -sf "${base}" "${OUT_DIR}/lib/${link_name}"
            fi
        fi
    done

# Patch RPATH so binary and bundled libs find each other
for bin in "${OUT_DIR}/bin/"*; do
    patchelf --set-rpath '$ORIGIN/../lib' "${bin}"
done
for so in "${OUT_DIR}/lib/"*.so.*; do
    [ -L "${so}" ] && continue
    patchelf --set-rpath '$ORIGIN' "${so}"
done

chmod +x "${OUT_DIR}/bin/qemu-system-x86_64"

echo ""
echo "Build complete."
echo "  bin/qemu-system-x86_64"
echo "  lib/ ($(ls "${OUT_DIR}/lib/" | wc -l) files)"
echo "  share/qemu/ ($(ls "${OUT_DIR}/share/qemu/" | wc -l) files)"
