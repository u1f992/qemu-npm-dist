#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
QEMU_SRC="${SCRIPT_DIR}/../qemu"
BUILD_DIR="${SCRIPT_DIR}/build"
INSTALL_DIR="${SCRIPT_DIR}/install"
OUT_DIR="${SCRIPT_DIR}"

HOST=x86_64-w64-mingw32
MINGW=/mingw64

# --- Phase 1: Configure ---
mkdir -p "${BUILD_DIR}"
cd "${BUILD_DIR}"

export PKG_CONFIG_LIBDIR="${MINGW}/lib/pkgconfig:${MINGW}/share/pkgconfig"

"${QEMU_SRC}/configure" \
    --cross-prefix=${HOST}- \
    --target-list=x86_64-softmmu \
    --without-default-features \
    --enable-tcg \
    --enable-whpx \
    --enable-slirp \
    --enable-pixman \
    --enable-tools \
    --enable-vvfat \
    --enable-strip \
    --disable-guest-agent-msi \
    --disable-werror \
    --disable-docs \
    --extra-cflags="-idirafter ${MINGW}/include" \
    --extra-ldflags="-L${MINGW}/lib" \
    --prefix="${INSTALL_DIR}"

# --- Phase 2: Build ---
ninja

# --- Phase 3: Install to staging area ---
DESTDIR="" ninja install

# --- Phase 4: Collect artifacts ---

# Binaries
mkdir -p "${OUT_DIR}/bin"
for exe in qemu-system-x86_64.exe qemu-system-x86_64w.exe qemu-img.exe; do
    for dir in "${INSTALL_DIR}/bin" "${INSTALL_DIR}"; do
        if [ -f "${dir}/${exe}" ]; then
            cp "${dir}/${exe}" "${OUT_DIR}/bin/"
            break
        fi
    done
done

# Firmware (Windows install puts files in share/ directly, not share/qemu/)
mkdir -p "${OUT_DIR}/share/qemu"
for dir in "${INSTALL_DIR}/share/qemu" "${INSTALL_DIR}/share"; do
    cp "${dir}/"*.bin "${OUT_DIR}/share/qemu/" 2>/dev/null || true
    cp "${dir}/"*.rom "${OUT_DIR}/share/qemu/" 2>/dev/null || true
done

# DLLs — collect all required runtime DLLs into bin/ (no RPATH on Windows)

# MinGW runtime DLLs
for dll in libgcc_s_seh-1.dll libstdc++-6.dll; do
    find /usr/lib/gcc/${HOST}/ -name "$dll" -exec cp {} "${OUT_DIR}/bin/" \; 2>/dev/null || true
done
cp /usr/${HOST}/lib/libwinpthread-1.dll "${OUT_DIR}/bin/" 2>/dev/null || true

# MSYS2 library DLLs — use objdump to find actual dependencies
NEEDED_DLLS=$( \
    ${HOST}-objdump -p "${OUT_DIR}/bin/qemu-system-x86_64.exe" 2>/dev/null | \
    grep "DLL Name:" | awk '{print $3}' | \
    grep -iv "KERNEL32\|msvcrt\|ADVAPI32\|USER32\|WS2_32\|ole32\|SHELL32\|WINMM\|ntdll\|IPHLPAPI\|SETUPAPI\|VERSION\|IMM32\|GDI32\|SHLWAPI\|WinHv\|bcrypt\|powrprof\|COMCTL32\|PATHCCH\|SYNCHRONIZATION" \
    || true)

for dll in $NEEDED_DLLS; do
    if [ -f "${MINGW}/bin/${dll}" ]; then
        cp "${MINGW}/bin/${dll}" "${OUT_DIR}/bin/"
    fi
done

# Recurse: check DLLs of DLLs
for copied_dll in "${OUT_DIR}/bin/"*.dll; do
    MORE_DLLS=$( \
        ${HOST}-objdump -p "${copied_dll}" 2>/dev/null | \
        grep "DLL Name:" | awk '{print $3}' | \
        grep -iv "KERNEL32\|msvcrt\|ADVAPI32\|USER32\|WS2_32\|ole32\|SHELL32\|WINMM\|ntdll\|IPHLPAPI\|SETUPAPI\|VERSION\|IMM32\|GDI32\|SHLWAPI\|WinHv\|bcrypt\|powrprof\|COMCTL32\|PATHCCH\|SYNCHRONIZATION\|api-ms-" \
        || true)
    for dll in $MORE_DLLS; do
        if [ -f "${MINGW}/bin/${dll}" ] && [ ! -f "${OUT_DIR}/bin/${dll}" ]; then
            cp "${MINGW}/bin/${dll}" "${OUT_DIR}/bin/"
        fi
    done
done

echo ""
echo "Build complete."
echo "  bin/ ($(ls "${OUT_DIR}/bin/" | wc -l) files)"
echo "  share/qemu/ ($(ls "${OUT_DIR}/share/qemu/" | wc -l) files)"
