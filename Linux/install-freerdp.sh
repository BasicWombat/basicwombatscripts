#!/usr/bin/env bash
# Build and install FreeRDP from source with Entra ID (AAD) WebView sign-in.
# Pinned to FreeRDP 3.25.0 by default. Supports Ubuntu/Debian, Arch/CachyOS, Fedora.
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/<owner>/<repo>/main/install-freerdp.sh | bash
#   FREERDP_VERSION=3.25.0 ./install-freerdp.sh     # override the tag if ever needed
#   BUILD_DIR=~/src ./install-freerdp.sh            # choose where the source is cloned

set -euo pipefail

FREERDP_VERSION="${FREERDP_VERSION:-3.25.0}"
BUILD_DIR="${BUILD_DIR:-$HOME/src}"
SRC_DIR="$BUILD_DIR/FreeRDP-$FREERDP_VERSION"

log()  { printf '\n\033[1;34m==>\033[0m %s\n' "$*"; }
die()  { printf '\n\033[1;31mError:\033[0m %s\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] && die "Run this as your normal user, not root. It will call sudo when needed."
command -v sudo >/dev/null || die "sudo is required."
[[ -r /etc/os-release ]] || die "Cannot detect distro (/etc/os-release missing)."

# shellcheck disable=SC1091
. /etc/os-release
DISTRO_IDS="${ID:-} ${ID_LIKE:-}"

install_deps_ubuntu() {
  sudo apt update
  sudo apt install -y build-essential cmake ninja-build git pkg-config
  sudo apt install -y \
    libssl-dev libx11-dev libxext-dev libxinerama-dev libxcursor-dev \
    libxkbfile-dev libxrandr-dev libxi-dev libxrender-dev \
    libpulse-dev libasound2-dev libcups2-dev \
    libwayland-dev libxv-dev libxdamage-dev \
    libavcodec-dev libavutil-dev libswscale-dev \
    libusb-1.0-0-dev libpcsclite-dev \
    libcjson-dev libwebkit2gtk-4.1-dev \
    libsystemd-dev libfuse3-dev libkrb5-dev libv4l-dev
}

install_deps_arch() {
  sudo pacman -Syu --noconfirm
  sudo pacman -S --needed --noconfirm base-devel cmake ninja git pkgconf
  sudo pacman -S --needed --noconfirm \
    openssl libx11 libxext libxinerama libxcursor \
    libxkbfile libxrandr libxi libxrender \
    libpulse alsa-lib libcups \
    wayland libxv libxdamage \
    ffmpeg \
    libusb pcsclite \
    cjson webkit2gtk-4.1 \
    systemd-libs fuse3 krb5 v4l-utils
}

install_deps_fedora() {
  sudo dnf update -y
  sudo dnf install -y gcc gcc-c++ make cmake ninja-build git pkgconfig
  sudo dnf install -y \
    openssl-devel libX11-devel libXext-devel libXinerama-devel libXcursor-devel \
    libxkbfile-devel libXrandr-devel libXi-devel libXrender-devel \
    pulseaudio-libs-devel alsa-lib-devel cups-devel \
    wayland-devel libXv-devel libXdamage-devel \
    ffmpeg-free-devel \
    libusb1-devel pcsc-lite-devel \
    cjson-devel webkit2gtk4.1-devel \
    systemd-devel fuse3-devel krb5-devel libv4l-devel
}

log "Installing dependencies for ${PRETTY_NAME:-$ID}"
case " $DISTRO_IDS " in
  *" ubuntu "*|*" debian "*) install_deps_ubuntu ;;
  *" arch "*|*" cachyos "*)  install_deps_arch ;;
  *" fedora "*)              install_deps_fedora ;;
  *) die "Unsupported distro: ${ID:-unknown}. Supported: Ubuntu/Debian, Arch/CachyOS, Fedora." ;;
esac

log "Fetching FreeRDP $FREERDP_VERSION into $SRC_DIR"
mkdir -p "$BUILD_DIR"
if [[ -d "$SRC_DIR/.git" ]]; then
  echo "Source already present, reusing it (delete $SRC_DIR to force a fresh clone)."
else
  git clone --depth 1 --branch "$FREERDP_VERSION" \
    --recurse-submodules --shallow-submodules \
    https://github.com/FreeRDP/FreeRDP.git "$SRC_DIR"
fi
cd "$SRC_DIR"

log "Configuring"
cmake -B build -S . -GNinja -Wno-dev \
  -DCMAKE_BUILD_TYPE=Release \
  -DWITH_CLIENT_SDL=OFF \
  -DWITH_WEBVIEW=ON \
  -DWITH_AAD=ON \
  -DWITH_CJSON=ON \
  -DWITH_OPENSSL=ON \
  -DWITH_PULSE=ON \
  -DCHANNEL_RDPECAM_CLIENT=ON \
  -DWITH_X11=ON

log "Building with $(nproc) jobs"
cmake --build build -j"$(nproc)"

log "Installing (sudo)"
sudo cmake --install build
sudo ldconfig

log "Verifying"
hash -r
if ! command -v xfreerdp >/dev/null; then
  die "xfreerdp not found on PATH after install (check /usr/local/bin is on your PATH)."
fi
echo "Installed: $(command -v xfreerdp)"
xfreerdp /version || true
if xfreerdp /buildconfig 2>/dev/null | grep -qi 'WITH_WEBVIEW=ON'; then
  echo "WebView (AAD sign-in) support: enabled"
else
  xfreerdp /buildconfig 2>/dev/null | grep -i webview || true
  echo "Warning: could not confirm WITH_WEBVIEW=ON in the build config." >&2
fi

log "Done. FreeRDP $FREERDP_VERSION is installed."
