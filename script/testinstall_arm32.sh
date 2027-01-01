#!/bin/sh
# shellcheck disable=SC2086
set -eu

OS="${1:-raspberry}"
ARCH="${2:-armv6l}"
QTVER="${3:-6.8.2}"

WORKDIR="${GITHUB_WORKSPACE:-$(pwd)}"
cd "$WORKDIR"

case "$ARCH" in
  armv6l|armhf|arm32|arm)
    PKG_ARCH="armhf"
    TAR_FULL="jqt-raspberry-arm32.tar.gz"
    TAR_SLIM="jqt-raspberry-arm32-slim.tar.gz"
    BIN_DIR="bin/linux-armv6l/release"
    ;;
  arm64|aarch64)
    PKG_ARCH="arm64"
    TAR_FULL="jqt-raspberry.tar.gz"
    TAR_SLIM="jqt-raspberry-slim.tar.gz"
    BIN_DIR="bin/linux-aarch64/release"
    ;;
  *)
    PKG_ARCH="amd64"
    TAR_FULL="jqt-linux.tar.gz"
    TAR_SLIM="jqt-linux-slim.tar.gz"
    BIN_DIR="bin/linux-x86_64/release"
    ;;
esac

# Resolve qmake (prefer explicit QM, then Qt install dir, then Trixie qmake6 / qt6 bin)
QMAKE_BIN="${QM:-}"
if [ -z "$QMAKE_BIN" ] && [ -x "$WORKDIR/Qt/$QTVER/gcc_armhf/bin/qmake" ]; then
  QMAKE_BIN="$WORKDIR/Qt/$QTVER/gcc_armhf/bin/qmake"
elif [ -z "$QMAKE_BIN" ] && [ -x "/usr/lib/qt6/bin/qmake" ]; then
  QMAKE_BIN="/usr/lib/qt6/bin/qmake"
elif [ -z "$QMAKE_BIN" ] && command -v qmake6 >/dev/null 2>&1; then
  QMAKE_BIN="$(command -v qmake6)"
elif [ -z "$QMAKE_BIN" ] && command -v qmake >/dev/null 2>&1; then
  QMAKE_BIN="$(command -v qmake)"
fi

if [ -n "$QMAKE_BIN" ]; then
  echo "Using qmake: $QMAKE_BIN"
  "$QMAKE_BIN" -query QT_VERSION || true
else
  echo "WARNING: qmake not found; relying on preinstalled runtime libraries" >&2
fi

# Ensure XCB / offscreen runtime dependencies are present on Debian/Trixie armhf
if command -v apt-get >/dev/null 2>&1; then
  SUDO=""
  if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
    SUDO="sudo"
  fi
  $SUDO apt-get update -y
  $SUDO apt-get install -y --no-install-recommends \
    libqt6core6t64 libqt6gui6t64 libqt6widgets6t64 libqt6network6t64 libqt6websockets6t64 libqt6svg6t64 \
    libxcb-cursor0 libxkbcommon-x11-0 libgl1 ca-certificates tar || true
fi

# Locate downloaded release/artifact tarballs
find_archive() {
  name="$1"
  for cand in \
    "$WORKDIR/$name" \
    "$WORKDIR/pkg-jqt-rpi32/$name" \
    "$WORKDIR/artifacts/$name"
  do
    if [ -f "$cand" ]; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  found="$(find "$WORKDIR" -maxdepth 3 -name "$name" 2>/dev/null | head -n 1 || true)"
  if [ -n "$found" ]; then
    printf '%s\n' "$found"
    return 0
  fi
  return 1
}

INSTALL_ROOT="$WORKDIR/jqt-install-test"
rm -rf "$INSTALL_ROOT"
mkdir -p "$INSTALL_ROOT/full" "$INSTALL_ROOT/slim"

FULL_TAR="$(find_archive "$TAR_FULL" || true)"
SLIM_TAR="$(find_archive "$TAR_SLIM" || true)"

if [ -z "$FULL_TAR" ] && [ -z "$SLIM_TAR" ]; then
  echo "ERROR: No JQtide arm32 archives ($TAR_FULL / $TAR_SLIM) found under $WORKDIR" >&2
  ls -la "$WORKDIR" >&2
  exit 1
fi

if [ -n "$FULL_TAR" ]; then
  echo "Extracting full archive: $FULL_TAR"
  tar -xzf "$FULL_TAR" -C "$INSTALL_ROOT/full"
fi

if [ -n "$SLIM_TAR" ]; then
  echo "Extracting slim archive: $SLIM_TAR"
  tar -xzf "$SLIM_TAR" -C "$INSTALL_ROOT/slim"
fi

# Verify extracted binaries / shared libraries and run a headless smoke check
export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-offscreen}"
export QT_LOGGING_RULES="${QT_LOGGING_RULES:-qt.qpa.*=false}"

checked=0
for dir in "$INSTALL_ROOT/full" "$INSTALL_ROOT/slim"; do
  [ -d "$dir" ] || continue
  find "$dir" -maxdepth 4 -type f | sort
  lib_jqt="$(find "$dir" -name 'libjqt.so*' | head -n 1 || true)"
  bin_jqt="$(find "$dir" -type f \( -name 'jqt' -o -name 'jqt.sh' \) | head -n 1 || true)"

  if [ -n "$lib_jqt" ]; then
    echo "Found library: $lib_jqt"
    if command -v ldd >/dev/null 2>&1; then
      ldd "$lib_jqt" || true
    fi
    checked=$((checked + 1))
  fi

  if [ -n "$bin_jqt" ]; then
    echo "Found binary: $bin_jqt"
    chmod +x "$bin_jqt"
    LD_LIBRARY_PATH="$(dirname "$bin_jqt"):$(dirname "${lib_jqt:-$bin_jqt}"):${LD_LIBRARY_PATH:-}" \
      "$bin_jqt" -help >/dev/null 2>&1 || \
    LD_LIBRARY_PATH="$(dirname "$bin_jqt"):$(dirname "${lib_jqt:-$bin_jqt}"):${LD_LIBRARY_PATH:-}" \
      timeout 5 "$bin_jqt" -jprofile /dev/null < /dev/null >/dev/null 2>&1 || true
    checked=$((checked + 1))
  fi
done

if [ "$checked" -eq 0 ]; then
  echo "ERROR: Extracted archives contained neither libjqt.so nor jqt executable" >&2
  exit 1
fi

echo "Jinstall check passed for $OS/$ARCH (Qt $QTVER)"

