FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

# Build tools and MinGW cross-compiler
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    ca-certificates \
    curl \
    git \
    ninja-build \
    pkg-config \
    python3 \
    python3-pip \
    python3-venv \
    mingw-w64-tools \
    g++-mingw-w64-x86-64 gcc-mingw-w64-x86-64 \
    bison flex \
    zstd \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install --break-system-packages "meson>=1.5.0"

# Download and extract MSYS2 MinGW packages for cross-compilation
# These provide GLib >= 2.66 and other libraries that QEMU requires.
# See BUILDING.md for background on why Weilnetz apt packages are insufficient.
RUN mkdir -p /mingw64 && cd /tmp && \
    MSYS2_REPO="https://repo.msys2.org/mingw/mingw64" && \
    PKGS=" \
        mingw-w64-x86_64-glib2-2.84.1-1-any.pkg.tar.zst \
        mingw-w64-x86_64-pixman-0.44.2-1-any.pkg.tar.zst \
        mingw-w64-x86_64-libslirp-4.9.0-1-any.pkg.tar.zst \
        mingw-w64-x86_64-zlib-1.3.1-1-any.pkg.tar.zst \
        mingw-w64-x86_64-pcre2-10.45-1-any.pkg.tar.zst \
        mingw-w64-x86_64-libffi-3.4.8-1-any.pkg.tar.zst \
        mingw-w64-x86_64-gettext-runtime-0.26-2-any.pkg.tar.zst \
        mingw-w64-x86_64-libiconv-1.18-1-any.pkg.tar.zst \
    " && \
    for pkg in $PKGS; do \
        echo "Downloading $pkg..." && \
        curl -sS -L -O "$MSYS2_REPO/$pkg" && \
        tar -I zstd -xf "$pkg" -C / && \
        rm "$pkg"; \
    done

# WHPX headers from MinGW-w64 master
RUN mkdir -p /usr/x86_64-w64-mingw32/sys-include \
    && cd /usr/x86_64-w64-mingw32/sys-include \
    && curl -sS -o winhvemulation.h "https://sourceforge.net/p/mingw-w64/mingw-w64/ci/master/tree/mingw-w64-headers/include/winhvemulation.h?format=raw" \
    && curl -sS -o winhvplatform.h "https://sourceforge.net/p/mingw-w64/mingw-w64/ci/master/tree/mingw-w64-headers/include/winhvplatform.h?format=raw" \
    && curl -sS -o winhvplatformdefs.h "https://sourceforge.net/p/mingw-w64/mingw-w64/ci/master/tree/mingw-w64-headers/include/winhvplatformdefs.h?format=raw" \
    && ln -s winhvemulation.h WinHvEmulation.h \
    && ln -s winhvplatform.h WinHvPlatform.h \
    && ln -s winhvplatformdefs.h WinHvPlatformDefs.h

USER ubuntu
