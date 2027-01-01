#!/bin/sh
set -evx

# argument is linux|darwin|raspberry|android|openbsd|freebsd|wasm [x64|x86|arm64|armv6l]
# wasm is experimental

echo "pwd $(pwd)"
echo "parameters $1 $2"
echo "uname -m  $(uname -m)"
echo "RUNNER_ARCH  $RUNNER_ARCH"

if [ "$2" = "x64" ]; then
  arch=x86_64
elif [ "$2" = "x86" ]; then
  arch=x86
elif [ "$2" = "arm64" ]; then
  arch=aarch64
elif [ "$2" = "armv6l" ]; then
  arch=armv6l
elif [ "$1" = "wasm" ]; then
  arch=wasm32
else
  arch="$(uname -m)"
fi

apt_pkg_exists() {
  apt-cache show "$1" >/dev/null 2>&1
}

install_apt_pkg() {
  pkg="$1"
  required="${2:-0}"

  if [ "$arch" = "armv6l" ] && [ "$RUNNER_ARCH" = "ARM64" ]; then
    if apt_pkg_exists "${pkg}:armhf"; then
      sudo apt-get install --no-install-recommends -y "${pkg}:armhf"
      return $?
    fi
  fi

  if apt_pkg_exists "$pkg"; then
    sudo apt-get install --no-install-recommends -y "$pkg"
    return $?
  fi

  if [ "$required" -eq 1 ]; then
    echo "ERROR: Required apt package not found: $pkg" >&2
    return 1
  fi
  echo "WARN: Optional apt package not found, skipping: $pkg" >&2
  return 0
}

f() {
  for pkg in "$@"; do
    case "$pkg" in
      libpulse0)
        if apt_pkg_exists "libpulse0t64"; then
          install_apt_pkg "libpulse0t64" 1
        else
          install_apt_pkg "libpulse0" 1
        fi
        ;;
      libasound2)
        if apt_pkg_exists "libasound2t64"; then
          install_apt_pkg "libasound2t64" 0
        else
          install_apt_pkg "libasound2" 0
        fi
        ;;
      libpulse-dev)
        install_apt_pkg "libpulse-dev" 1
        ;;
      *)
        install_apt_pkg "$pkg" 0
        ;;
    esac
  done
}

g() {
  if [ "$(id -u)" = 0 ]; then
    pkg_add "$@"
  else
    sudo pkg_add "$@"
  fi
}

h() { sudo pkg install -y "$@"; }

if [ "$1" = "linux" ] || [ "$1" = "raspberry" ]; then
  sudo apt-get update -y
  f libasound2
  f libegl1
  f libegl1-mesa
  f libgl1-mesa-dev
  f libgl1-mesa-dri
  f libopus0
  f libpulse0
  f libpulse-dev
  # f libxcb-cursor0
  f libxcb-cursor-dev
  f libxkbcommon-dev
  f minizip
  f pipewire
  f zlib1g
  sudo ldconfig
elif [ "$1" = "openbsd" ]; then
  g libxcb-cursor0
elif [ "$1" = "freebsd" ]; then
  h libxcb-cursor0
fi

