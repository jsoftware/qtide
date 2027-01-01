#!/bin/sh
set -eu

export QT_QPA_PLATFORM=offscreen

OS="${1:-linux}"
ARCH="${2:-x64}"
QT_VERSION="${3:-}"

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
JINSTALL_SH="$SCRIPT_DIR/jinstall.sh"
WORK_DIR="$(pwd)"
QT1_DIR="$WORK_DIR/qt1"
QT2_DIR="$WORK_DIR/qt2"

if [ ! -f "$JINSTALL_SH" ]; then
  echo "Missing $JINSTALL_SH" >&2
  exit 1
fi

artifact_names() {
  os_name="$1"
  arch_name="$2"
  case "$os_name:$arch_name" in
    darwin:x64|macos:x64|darwin:arm64|macos:arm64)
      SLIM_PKG="jqt-mac-slim.tar.gz"
      FULL_PKG="jqt-mac.tar.gz"
      ;;
    linux:x64|linux:amd64)
      SLIM_PKG="jqt-linux-slim.tar.gz"
      FULL_PKG="jqt-linux.tar.gz"
      ;;
    linux:x86|linux:i386)
      SLIM_PKG="jqt-linux32-slim.tar.gz"
      FULL_PKG="jqt-linux32.tar.gz"
      ;;
    linux:arm64|linux:aarch64)
      SLIM_PKG="jqt-linux-arm64-slim.tar.gz"
      FULL_PKG="jqt-linux-arm64.tar.gz"
      ;;
    raspberry:arm64|linux:rpi64|linux:rpi)
      SLIM_PKG="jqt-raspberry-slim.tar.gz"
      FULL_PKG="jqt-raspberry.tar.gz"
      ;;
    raspberry:armv6l|linux:rpi32|linux:armhf|linux:armv7l)
      SLIM_PKG="jqt-raspberry-arm32-slim.tar.gz"
      FULL_PKG="jqt-raspberry-arm32.tar.gz"
      ;;
    freebsd:x64|freebsd:amd64)
      SLIM_PKG="jqt-freebsd-slim.tar.gz"
      FULL_PKG="jqt-freebsd.tar.gz"
      ;;
    freebsd:arm64|freebsd:aarch64)
      SLIM_PKG="jqt-freebsd-arm64-slim.tar.gz"
      FULL_PKG="jqt-freebsd-arm64.tar.gz"
      ;;
    openbsd:x64|openbsd:amd64)
      SLIM_PKG="jqt-openbsd-slim.tar.gz"
      FULL_PKG="jqt-openbsd.tar.gz"
      ;;
    openbsd:arm64|openbsd:aarch64)
      SLIM_PKG="jqt-openbsd-arm64-slim.tar.gz"
      FULL_PKG="jqt-openbsd-arm64.tar.gz"
      ;;
    wasm:x86|wasm:wasm32)
      SLIM_PKG="jqt-wasm32-slim.zip"
      FULL_PKG="jqt-wasm32.zip"
      ;;
    *)
      echo "Unsupported OS/Arch for artifact mapping: $os_name/$arch_name" >&2
      exit 1
      ;;
  esac
}

release_zip_name() {
  os_name="$1"
  arch_name="$2"
  case "$os_name:$arch_name" in
    darwin:x64|macos:x64)                            echo "m64.zip" ;;
    darwin:arm64|macos:arm64)                        echo "m64arm.zip" ;;
    linux:x86|linux:i386)                            echo "l32.zip" ;;
    linux:x64|linux:amd64)                           echo "l64.zip" ;;
    raspberry:armv6l|linux:rpi32|linux:armhf|linux:armv7l) echo "rpi32.zip" ;;
    raspberry:arm64|linux:rpi64|linux:rpi|linux:arm64|linux:aarch64) echo "rpi64.zip" ;;
    freebsd:x64|freebsd:amd64)                       echo "fbsd64.zip" ;;
    freebsd:arm64|freebsd:aarch64)                   echo "fbsdarm64.zip" ;;
    openbsd:x64|openbsd:amd64)                       echo "obsd64.zip" ;;
    openbsd:arm64|openbsd:aarch64)                   echo "obsdarm64.zip" ;;
    wasm:*|wasm32:*)                                 echo "wasm32.zip" ;;
    win:x86|windows:x86)                             echo "w32.zip" ;;
    win:x64|windows:x64)                             echo "w64.zip" ;;
    win:arm64|windows:arm64)                         echo "warm64.zip" ;;
    *)
      echo "Unsupported OS/Arch for release jconsole zip: $os_name/$arch_name" >&2
      exit 1
      ;;
  esac
}

release_zip_folder() {
  case "$1" in
    l32.zip|w32.zip|wasm32.zip)
      echo "j32"
      ;;
    m64.zip|m64arm.zip|l64.zip|rpi32.zip|rpi64.zip|fbsd64.zip|fbsdarm64.zip|obsd64.zip|obsdarm64.zip|w64.zip|warm64.zip)
      echo "j64"
      ;;
    *)
      echo ""
      ;;
  esac
}

detect_zip_top_folder() {
  zip_path="$1"

  unzip -Z1 "$zip_path" 2>/dev/null | awk '
    {
      gsub(/\\/, "/")
      n = split($0, parts, "/")
      top = parts[1]
      if (top != "" && top != "__MACOSX") {
        seen[top] = 1
        count++
      }
    }
    END {
      if (count == 0) exit 1
      uniq = 0
      for (k in seen) { last = k; uniq++ }
      if (uniq == 1) { print last; exit 0 }
      exit 2
    }
  '
}

find_local_artifact() {
  pkg_name="$1"
  find "$WORK_DIR" -name "$pkg_name" -type f 2>/dev/null | head -n 1
}

resolve_bin_dir() {
  root_dir="$1"
  if [ -d "$root_dir/j9.8/bin" ]; then
    echo "$root_dir/j9.8/bin"
  elif [ -d "$root_dir/bin" ]; then
    echo "$root_dir/bin"
  else
    mkdir -p "$root_dir/j9.8/bin"
    echo "$root_dir/j9.8/bin"
  fi
}

extract_tar_gz() {
  archive_path="$1"
  out_dir="$2"
  if tar --no-same-owner -tzf "$archive_path" >/dev/null 2>&1; then
    tar --no-same-owner -xzf "$archive_path" -C "$out_dir"
  else
    tar -xzf "$archive_path" -C "$out_dir"
  fi
}

expand_flattened_zip() {
  zip_path="$1"
  dest_dir="$2"
  expected_folder="${3:-}"
  tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/joverlay.XXXXXX")"
  trap 'rm -rf "$tmp_dir"' EXIT INT TERM

  unzip -q -o "$zip_path" -d "$tmp_dir"

  detected_folder=""
  rc=0
  detected_folder="$(detect_zip_top_folder "$zip_path")" || rc=$?

  source_root="$tmp_dir"
  case "$rc" in
    0)
      if [ -n "$expected_folder" ] && [ "$detected_folder" != "$expected_folder" ]; then
        echo "Warning: $(basename "$zip_path") top-level folder is '$detected_folder' (expected '$expected_folder')." >&2
      fi
      if [ -d "$tmp_dir/$detected_folder" ]; then
        source_root="$tmp_dir/$detected_folder"
      fi
      ;;
    2)
      if [ -n "$expected_folder" ] && [ -d "$tmp_dir/$expected_folder" ]; then
        source_root="$tmp_dir/$expected_folder"
      fi
      ;;
    *)
      echo "Error: unable to inspect or empty zip '$zip_path'." >&2
      exit 1
      ;;
  esac

  find "$source_root" -type f -exec cp -f {} "$dest_dir/" \;
  rm -rf "$tmp_dir"
  trap - EXIT INT TERM
}

install_local_artifact_overlay() {
  root_dir="$1"
  pkg_name="$2"
  pkg_path="$(find_local_artifact "$pkg_name")"
  if [ -z "$pkg_path" ]; then
    echo "Missing exact artifact '$pkg_name' under $WORK_DIR." >&2
    exit 1
  fi
  bin_dir="$(resolve_bin_dir "$root_dir")"
  echo "Overlaying $pkg_path into $bin_dir ..."

  case "$pkg_path" in
    *.tar.gz|*.tgz)
      tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/joverlay.XXXXXX")"
      trap 'rm -rf "$tmp_dir"' EXIT INT TERM
      extract_tar_gz "$pkg_path" "$tmp_dir"
      find "$tmp_dir" -type f -exec cp -f {} "$bin_dir/" \;
      rm -rf "$tmp_dir"
      trap - EXIT INT TERM
      ;;
    *.zip)
      expand_flattened_zip "$pkg_path" "$bin_dir"
      ;;
    *)
      echo "Unsupported archive format: $pkg_path" >&2
      exit 1
      ;;
  esac
}

install_release_jconsole_overlay() {
  root_dir="$1"
  os_name="$2"
  arch_name="$3"
  rel_zip="$(release_zip_name "$os_name" "$arch_name")"
  rel_folder="$(release_zip_folder "$rel_zip")"
  url="https://github.com/jsoftware/jsource/releases/download/build/$rel_zip"
  bin_dir="$(resolve_bin_dir "$root_dir")"
  tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/jrelzip.XXXXXX")"
  trap 'rm -rf "$tmp_dir"' EXIT INT TERM
  zip_path="$tmp_dir/$rel_zip"

  echo "Downloading release jconsole overlay $url ..."
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$url" -o "$zip_path"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO "$zip_path" "$url"
  else
    echo "Neither curl nor wget is available to download $url" >&2
    exit 1
  fi

  echo "Overlaying $rel_zip ($rel_folder) into $bin_dir ..."
  expand_flattened_zip "$zip_path" "$bin_dir" "$rel_folder"
  rm -rf "$tmp_dir"
  trap - EXIT INT TERM
}

find_binary() {
  root_dir="$1"
  name="$2"
  find "$root_dir" -name "$name" -type f 2>/dev/null | head -n 1
}

test_installed_jqt() {
  root_dir="$1"
  install_release_jconsole_overlay "$root_dir" "$OS" "$ARCH"

  jcon="$(find_binary "$root_dir" "jconsole")"
  if [ -z "$jcon" ]; then
    echo "Missing jconsole under $root_dir" >&2
    exit 1
  fi
  chmod +x "$jcon" 2>/dev/null || true
  "$jcon" -js 'exit 0[stderr JVERSION'

  jqt_bin="$(find_binary "$root_dir" "jqt")"
  if [ -z "$jqt_bin" ]; then
    jqt_bin="$(find_binary "$root_dir" "jqt.command")"
  fi
  if [ -z "$jqt_bin" ]; then
    echo "Missing jqt under $root_dir" >&2
    exit 1
  fi
  chmod +x "$jqt_bin" 2>/dev/null || true
  "$jqt_bin" -js 'exit 0[stderr JVERSION'
}

artifact_names "$OS" "$ARCH"
FULL_PKG_PATH="$(find_local_artifact "$FULL_PKG")"
HAS_FULL_ARTIFACT=0
if [ -n "$FULL_PKG_PATH" ]; then
  HAS_FULL_ARTIFACT=1
else
  echo "Full artifact '$FULL_PKG' not found; skipping qt2 install and test."
fi

rm -rf "$QT1_DIR"
if [ "$HAS_FULL_ARTIFACT" -eq 1 ]; then
  rm -rf "$QT2_DIR"
fi

echo "Installing slim Jqt ($OS/$ARCH) into $QT1_DIR ..."
printf 'y\n' | ARCH="$ARCH" sh "$JINSTALL_SH" --path "$QT1_DIR" --qt slim --no-addons --no-shortcuts
install_local_artifact_overlay "$QT1_DIR" "$SLIM_PKG"

if [ "$HAS_FULL_ARTIFACT" -eq 1 ]; then
  echo "Installing full Jqt ($OS/$ARCH) into $QT2_DIR ..."
  printf 'y\n' | ARCH="$ARCH" sh "$JINSTALL_SH" --path "$QT2_DIR" --qt full --no-addons --no-shortcuts
  install_local_artifact_overlay "$QT2_DIR" "$FULL_PKG"
fi

test_installed_jqt "$QT1_DIR" "$ARCH"
if [ "$HAS_FULL_ARTIFACT" -eq 1 ]; then
  test_installed_jqt "$QT2_DIR" "$ARCH"
fi

echo "Unix jinstall test passed ($OS/$ARCH, Qt=$QT_VERSION, FullArtifact=$HAS_FULL_ARTIFACT)."

