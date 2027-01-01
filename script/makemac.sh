#!/bin/sh
# shellcheck disable=SC2086
set -eu

# arg1: mac | ios | ios-sim
# arg2: Qt version, e.g. "6.10.3"

echo "pwd $(pwd)"
echo "parameters ${1:-} ${2:-}"

TARGET_OS="${1:-}"
export QTLIBVER="${2:-}"
WORKDIR="${GITHUB_WORKSPACE:-$(pwd)}"

if [ -z "${MAKEFLAGS:-}" ]; then
  if [ "$(uname -s)" = "Linux" ]; then
    par=$(nproc)
  else
    par=$(sysctl -n hw.ncpu)
  fi
  export MAKEFLAGS="-j$par"
fi
echo "MAKEFLAGS=$MAKEFLAGS"

maketar() {
  dir="$1"
  chmod -R u+rwX,go+rX "$dir"
  (cd "$dir" && tar -czvf ../"$dir".tar.gz -- *)
}

merge_universal_dir() {
  arch_x64_dir="$1"
  arch_arm_dir="$2"
  out_dir="$3"
  rm -rf "$out_dir"
  mkdir -p "$out_dir"

  if [ -d "$arch_x64_dir" ] && [ -d "$arch_arm_dir" ]; then
    cp -R "$arch_x64_dir/." "$out_dir/"
    find "$arch_x64_dir" -type f | while IFS= read -r f_x64; do
      rel="${f_x64#"$arch_x64_dir"/}"
      f_arm="$arch_arm_dir/$rel"
      f_out="$out_dir/$rel"
      if [ -f "$f_arm" ] && file -b "$f_x64" | grep -q "Mach-O" && file -b "$f_arm" | grep -q "Mach-O"; then
        mkdir -p "$(dirname "$f_out")"
        lipo -create "$f_x64" "$f_arm" -output "$f_out"
      fi
    done
  elif [ -d "$arch_x64_dir" ]; then
    cp -R "$arch_x64_dir/." "$out_dir/"
  elif [ -d "$arch_arm_dir" ]; then
    cp -R "$arch_arm_dir/." "$out_dir/"
  fi
}

resolve_ios_qmake() {
  qt_root="$1"
  for cand in \
    "${QM:-}" \
    "$qt_root/ios/bin/qmake" \
    "$qt_root/bin/qmake" \
    "$(command -v qmake 2>/dev/null || true)"; do
    if [ -n "$cand" ] && [ -x "$cand" ]; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  return 1
}

build_one_arch() {
  target_os="$1"
  arch_name="$2"
  qt_root="$3"
  stage_dir="$4"
  sdk_name="$5"
  deploy_target="${IOS_DEPLOYMENT_TARGET:-17.0}"

  if [ "$target_os" = "mac" ]; then
    export QMAKESPEC=macx-clang
    qmake_bin="$qt_root/macos/bin/qmake"
    [ -x "$qmake_bin" ] || qmake_bin="$qt_root/clang_64/bin/qmake"
    [ -x "$qmake_bin" ] || qmake_bin="${QM:-qmake}"
    arch_qmake_args="CONFIG+=$arch_name QMAKE_APPLE_DEVICE_ARCHS=$arch_name"
  else
    export QMAKESPEC=macx-ios-clang
    export IPHONEOS_DEPLOYMENT_TARGET="$deploy_target"
    SDKROOT="$(xcrun --sdk "$sdk_name" --show-sdk-path 2>/dev/null || true)"
    [ -n "$SDKROOT" ] && export SDKROOT
    qmake_bin="$(resolve_ios_qmake "$qt_root" || true)"
    if [ -z "$qmake_bin" ]; then
      echo "ERROR: qmake not found for iOS under $qt_root" >&2
      exit 1
    fi
    arch_qmake_args="CONFIG+=$arch_name QMAKE_TARGET_ARCH=$arch_name QMAKE_APPLE_DEVICE_ARCHS=$arch_name QMAKE_MAC_SDK=$sdk_name QMAKE_IOS_DEPLOYMENT_TARGET=$deploy_target IPHONEOS_DEPLOYMENT_TARGET=$deploy_target"
    if [ "$sdk_name" = "iphoneos" ]; then
      arch_qmake_args="$arch_qmake_args CONFIG+=iphoneos CONFIG-=iphonesimulator QMAKE_APPLE_SIMULATOR_ARCHS="
    else
      arch_qmake_args="$arch_qmake_args CONFIG+=iphonesimulator CONFIG-=iphoneos QMAKE_APPLE_SIMULATOR_ARCHS=$arch_name"
    fi
  fi

  ./clean.l64
  rm -rf "$stage_dir"
  mkdir -p "$stage_dir"

  if [ "$target_os" = "mac" ]; then
    (cd lib && rm -f .qmake.stash Makefile && "$qmake_bin" $arch_qmake_args && make)
    (cd main && rm -f .qmake.stash Makefile && "$qmake_bin" $arch_qmake_args && make)
  else
    warn_override=""
    if [ "$arch_name" = "arm64" ]; then
      warn_override='QMAKE_CFLAGS_WARN_ON+=-Wno-error=implicit-function-declaration QMAKE_CXXFLAGS_WARN_ON+=-Wno-error=implicit-function-declaration'
    fi
    # iOS builds staticlib (libjqt.a) only; main/ requires linking J engine libj.a
    (
      cd lib
      rm -f .qmake.stash Makefile
      "$qmake_bin" -spec macx-ios-clang $arch_qmake_args $warn_override
      make
    )
  fi

  norm_arch="$arch_name"
  [ "$norm_arch" = "arm64" ] && norm_arch="aarch64"

  src_bin=""
  for cand in \
    "bin/$target_os-$norm_arch/release" \
    "bin/$target_os-$arch_name/release" \
    "bin/ios-$norm_arch/release" \
    "bin/ios-$arch_name/release" \
    "bin/ios-$arch_name/Release-$sdk_name"; do
    if [ -d "$cand" ]; then
      src_bin="$cand"
      break
    fi
  done

  if [ -n "$src_bin" ]; then
    cp -R "$src_bin/." "$stage_dir/"
    if [ "$target_os" = "mac" ]; then
      mv "$stage_dir/jqt.app/Contents/MacOS/jqt" "$stage_dir/" 2>/dev/null || true
      rm -rf "$stage_dir/jqt.app"
    fi
  fi
}

run_target() {
  target_os="$1"
  qt_ver="$2"
  pkg_name="jqt-$target_os"
  if [ "${JQTSLIM:-}" = "1" ]; then
    pkg_name="$pkg_name-slim"
  fi

  qt_x64="${QT_MACOS_ROOT:-$WORKDIR/Qt/$qt_ver}"
  qt_ios_dev="${QT_IOS_DEVICE_ROOT:-${QT_MACOS_ARM64_ROOT:-$WORKDIR/Qt/$qt_ver}}"
  qt_ios_sim="${QT_IOS_SIM_ROOT:-$WORKDIR/Qt/$qt_ver}"

  case "$target_os" in
    mac)
      build_one_arch "mac" "x86_64" "$qt_x64" ".stage_x64" "macosx"
      build_one_arch "mac" "arm64" "$qt_ios_dev" ".stage_arm64" "macosx"
      merge_universal_dir ".stage_x64" ".stage_arm64" "$pkg_name"
      rm -rf .stage_x64 .stage_arm64
      ;;
    ios)
      build_one_arch "ios" "arm64" "$qt_ios_dev" "$pkg_name" "iphoneos"
      ;;
    ios-sim)
      build_one_arch "ios-sim" "${IOS_SIM_ARCH:-arm64}" "$qt_ios_sim" "$pkg_name" "iphonesimulator"
      ;;
    *)
      echo "Unsupported target: $target_os" >&2
      exit 1
      ;;
  esac

  maketar "$pkg_name"
  rm -rf "$pkg_name"
}

case "$TARGET_OS" in
  mac)
    unset JQTSLIM || true
    run_target "mac" "$QTLIBVER"
    export JQTSLIM=1
    run_target "mac" "$QTLIBVER"
    ;;
  ios|ios-sim)
    export JQTSLIM=1
    run_target "$TARGET_OS" "$QTLIBVER"
    ;;
  *)
    echo "Usage: $0 {mac|ios|ios-sim} <qt_version>" >&2
    exit 1
    ;;
esac

./clean.l64 || true

