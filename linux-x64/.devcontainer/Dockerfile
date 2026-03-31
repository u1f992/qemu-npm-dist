FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    ca-certificates \
    git \
    libglib2.0-dev \
    libpixman-1-dev \
    libattr1-dev \
    libslirp-dev \
    ninja-build \
    patchelf \
    pkg-config \
    python3 \
    python3-pip \
    python3-venv \
    zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

RUN pip3 install --break-system-packages "meson>=1.5.0"

USER ubuntu
