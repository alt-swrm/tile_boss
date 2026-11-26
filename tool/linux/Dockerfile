# Linux release builds on Ubuntu 22.04 (glibc 2.35), so the bundle and the
# AppImage run on 22.04 and anything newer. Built and run by tool/linux/build.sh.
FROM ubuntu:22.04

ARG FLUTTER_VERSION
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl git unzip xz-utils zip file rsync \
      clang cmake ninja-build pkg-config libgtk-3-dev \
      librsvg2-bin \
    && rm -rf /var/lib/apt/lists/*

# Rust for the core (cargokit builds it during `flutter build linux`).
ENV RUSTUP_HOME=/opt/rustup PATH=/opt/cargo/bin:/opt/flutter/bin:$PATH
RUN curl -fsSL https://sh.rustup.rs | CARGO_HOME=/opt/cargo sh -s -- -y --profile minimal --default-toolchain stable --no-modify-path

RUN git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git /opt/flutter \
    && git config --system --add safe.directory '*' \
    && HOME=/tmp flutter config --no-analytics --no-cli-animations \
    && HOME=/tmp flutter precache --linux --no-android --no-ios --no-web

# The build runs as the host user: the SDKs and the work volume are shared.
RUN chmod -R a+rwX /opt/rustup /opt/cargo /opt/flutter \
    && mkdir -m 1777 /work
