#!/bin/sh
# shellcheck disable=SC2086
set -evx

# argument is linux|darwin|raspberry|android|openbsd|freebsd|wasm [x64|x86|arm64|armv7a|armv6l|wasm32|wasm64] Qtver
# wasm is experimental
# Qt version, e.g. "5.15.2"

echo "pwd $(pwd)"
echo "parameters $1 $2 $3"
echo "uname -m  $(uname -m)"
echo "RUNNER_ARCH  ${RUNNER_ARCH:-}"

export QTLIBVER="$3"
WORKDIR="${GITHUB_WORKSPACE:-$(pwd)}"

if [ "$1" = "wasm" ]; then
 if [ "$2" = "wasm64" ]; then
  arch=wasm64
 else
  arch=wasm32
 fi
elif [ "$1" = "android" ]; then
 if [ "$2" = "armv7a" ]; then
  arch=armv7
 elif [ "$2" = "x86_64" ] || [ "$2" = "x64" ]; then
  arch=x86_64
 elif [ "$2" = "x86" ]; then
  arch=x86
 else
  arch=arm64_v8a
 fi
elif [ "$2" = "x64" ]; then
 arch=x86_64
elif [ "$2" = "x86" ]; then
 arch=x86
elif [ "$2" = "arm64" ]; then
 arch=aarch64
elif [ "$2" = "armv6l" ]; then
 arch=armv6l
else
 arch="$(uname -m)"
fi

if [ -d "$WORKDIR/Qt/$3" ]; then
 ls -l "$WORKDIR/Qt/$3"
fi
B="$WORKDIR/Qt/$3/gcc_64/bin"
if [ "$1" != "wasm" ] && [ "$1" != "android" ] && [ -d "$B" ]; then
 export PATH="$B:$PATH"
fi

case $3 in
 6*) Qtver1="6" ;;
 5*) Qtver1="5" ;;
 *) Qtver1="4" ;;
esac

echo "MAKEFLAGS=${MAKEFLAGS:-}"
if [ "${MAKEFLAGS:-}" = '' ]; then
 if [ "$1" = "wasm" ]; then
  par=2
 elif [ "$1" = "linux" ] || [ "$1" = "raspberry" ]; then
  par=$(nproc)
 elif [ "$1" = "android" ]; then
  if command -v nproc >/dev/null 2>&1; then
   par=$(nproc)
  else
   par=$(sysctl -n hw.ncpu)
  fi
 elif [ "$1" = "darwin" ] || [ "$1" = "openbsd" ] || [ "$1" = "freebsd" ]; then
  par=$(sysctl -n hw.ncpu)
 else
  par=2
 fi
 export MAKEFLAGS=-j$par
fi
echo "MAKEFLAGS=$MAKEFLAGS"

# following required on github actions, not needed on desktop:
cp -R lib/images .

ANDROID_QMAKE_ARGS=""
if [ "$1" = "wasm" ]; then
 WASM_QT_DIR=""
 for d in \
  "$WORKDIR/Qt/$3/wasm_multithread" \
  "$WORKDIR/Qt/$3/wasm_singlethread"
 do
  if [ -x "$d/bin/qmake" ]; then
   WASM_QT_DIR="$d"
   break
  fi
 done
 if [ -z "$WASM_QT_DIR" ]; then
  echo "ERROR: Qt WebAssembly qmake not found under $WORKDIR/Qt/$3" >&2
  exit 1
 fi
 QM="$WASM_QT_DIR/bin/qmake"
 export QMAKESPEC=wasm-emscripten
elif [ "$1" = "android" ]; then
 ANDROID_QT_ARCH=""
 for cand in "android_${arch}" "android_armv7" "android_armv7a" "android_$2"; do
  if [ -x "$WORKDIR/Qt/$3/$cand/bin/qmake" ]; then
   ANDROID_QT_ARCH="$cand"
   break
  fi
 done
 if [ -z "$ANDROID_QT_ARCH" ]; then
  echo "ERROR: Qt Android qmake not found under $WORKDIR/Qt/$3" >&2
  exit 1
 fi
 QM="$WORKDIR/Qt/$3/$ANDROID_QT_ARCH/bin/qmake"
 export QMAKESPEC=android-clang

 if [ -z "${ANDROID_NDK_ROOT:-}" ]; then
  for d in \
   "${ANDROID_NDK_HOME:-}" \
   "${ANDROID_NDK:-}" \
   "${ANDROID_NDK_LATEST_HOME:-}" \
   ${ANDROID_SDK_ROOT:+"$ANDROID_SDK_ROOT/ndk/28.2.13676358"} \
   ${ANDROID_HOME:+"$ANDROID_HOME/ndk/28.2.13676358"}
  do
   if [ -n "$d" ] && [ -d "$d" ]; then
    ANDROID_NDK_ROOT="$d"
    break
   fi
  done
 fi
 if [ -z "${ANDROID_NDK_ROOT:-}" ]; then
  for d in "${ANDROID_SDK_ROOT:-/usr/local/lib/android/sdk}/ndk/"* "${ANDROID_HOME:-/nonexistent}/ndk/"*; do
   if [ -d "$d" ]; then
    ANDROID_NDK_ROOT="$d"
    break
   fi
  done
 fi
 if [ -z "${ANDROID_NDK_ROOT:-}" ] || [ ! -d "$ANDROID_NDK_ROOT" ]; then
  echo "ERROR: ANDROID_NDK_ROOT not found" >&2
  exit 1
 fi
 export ANDROID_NDK_ROOT

 export ANDROID_API_LEVEL="${ANDROID_API_LEVEL:-35}"
 export ANDROID_PLATFORM="${ANDROID_PLATFORM:-android-${ANDROID_API_LEVEL}}"
 ANDROID_QMAKE_ARGS="ANDROID_API_LEVEL=${ANDROID_API_LEVEL} ANDROID_PLATFORM=${ANDROID_PLATFORM} ANDROID_NDK_ROOT=${ANDROID_NDK_ROOT}"
elif [ "$1" = "openbsd" ]; then
 if [ $Qtver1 = "6" ]; then
  QM=/usr/local/lib/qt6/bin/qmake
 elif [ $Qtver1 = "5" ]; then
  QM=/usr/local/lib/qt5/bin/qmake
 else
  QM=/usr/local/lib/qt4/bin/qmake
 fi
elif [ "$1" = "freebsd" ]; then
 if [ $Qtver1 = "6" ]; then
  QM=/usr/local/lib/qt6/bin/qmake
 elif [ $Qtver1 = "5" ]; then
  QM=/usr/local/lib/qt5/bin/qmake
 else
  QM=/usr/local/lib/qt4/bin/qmake
 fi
elif [ "$1" = "raspberry" ]; then
 if [ "$2" = "armv6l" ]; then
  SUF=-arm32
  if [ -n "${QMAKESPEC:-}" ]; then
   :
  elif [ -x /usr/bin/arm-linux-gnueabi-g++ ] && [ "$(uname -m)" != "armv7l" ] && [ "$(uname -m)" != "armv6l" ]; then
   export QMAKESPEC=linux-arm-gnueabi-g++
  else
   export QMAKESPEC=linux-g++
  fi
  if [ -z "${QM:-}" ]; then
   if [ -x /usr/lib/qt6/bin/qmake ]; then
    QM=/usr/lib/qt6/bin/qmake
   elif command -v qmake6 >/dev/null 2>&1; then
    QM="$(command -v qmake6)"
   fi
  fi
 else
  export JQTRPATH=JQTRPATH
 fi
elif [ "$1" = "linux" ]; then
 QM=$B/qmake
 export QMAKESPEC=linux-g++-64
 export JQTRPATH=JQTRPATH
 # linux Qt 6.8.3 needs icu v73:
 if [ $Qtver1 = "6" ]; then
  cd icu
  tar -xzvf icu4c-73_2-Ubuntu22.04-x64.tgz
  sudo cp -r icu/usr/local/lib/* /usr/lib/x86_64-linux-gnu
  cd -
 fi
fi

maketar() {
 chmod -R u+rwX,go+rX "$1"
 (cd "$1" && tar -czvf ../"$1".tar.gz -- *)
}

run() {
 if [ "$1" = "wasm" ]; then
  if [ "$arch" = "wasm64" ]; then
   P=jqt-wasm64
  else
   P=jqt-wasm32
  fi
 elif [ "$1" = "android" ]; then
  P=jqt-android-"$2"
 else
  P=jqt-"$1""$SUF"
 fi
 if [ "${JQTSLIM:-}" = "1" ]; then
  P="$P"-slim
 fi

 ./clean.l64
 rm -rf "$P"
 cd lib
 rm -f .qmake.stash Makefile
 if [ "$1" = "wasm" ]; then
  "$QM" -spec wasm-emscripten "QMAKE_TARGET.arch=$arch" && emmake make || exit 1
 elif [ "$1" = "android" ]; then
  "$QM" -spec android-clang $ANDROID_QMAKE_ARGS && make || exit 1
 elif [ "$1" = "raspberry" ] && [ "$2" = "armv6l" ] && [ "${QMAKESPEC:-}" = "linux-g++" ]; then
  "$QM" -spec linux-g++ QMAKE_CC="${QMAKE_CC:-gcc}" QMAKE_CXX="${QMAKE_CXX:-g++}" QMAKE_LINK="${QMAKE_LINK:-g++}" && make || exit 1
 else
  "$QM" && make || exit 1
 fi
 cd -
 if [ "$1" != "android" ]; then
  if [ "$1" = "wasm" ]; then
   if [ "$arch" = "wasm64" ]; then
    JLIB_ZIP="wasm64.zip"
    JLIB_ENTRY="j64/libj.a"
   else
    JLIB_ZIP="wasm32.zip"
    JLIB_ENTRY="j32/libj.a"
   fi
   if [ ! -f "bin/wasm-$arch/release/libj.a" ]; then
    TMP_JLIB="$(mktemp -d)"
    curl -fsSL -L "https://github.com/jsoftware/jsource/releases/download/build/$JLIB_ZIP" -o "$TMP_JLIB/$JLIB_ZIP" || exit 1
    unzip -jo "$TMP_JLIB/$JLIB_ZIP" "$JLIB_ENTRY" -d "bin/wasm-$arch/release" || exit 1
    rm -rf "$TMP_JLIB"
   fi
   mkdir -p "bin/wasm-$arch/release"
   if [ ! -f "bin/wasm-$arch/release/libgmp.a" ]; then
    curl -fsSL -L "https://raw.githubusercontent.com/jsoftware/jsource/master/mpir/linux/$arch/libgmp.a" -o "bin/wasm-$arch/release/libgmp.a" || exit 1
   fi
  fi
  cd main
  rm -f .qmake.stash Makefile
  if [ "$1" = "wasm" ]; then
   "$QM" -spec wasm-emscripten "QMAKE_TARGET.arch=$arch" && emmake make || exit 1
  elif [ "$1" = "raspberry" ] && [ "$2" = "armv6l" ] && [ "${QMAKESPEC:-}" = "linux-g++" ]; then
   "$QM" -spec linux-g++ QMAKE_CC="${QMAKE_CC:-gcc}" QMAKE_CXX="${QMAKE_CXX:-g++}" QMAKE_LINK="${QMAKE_LINK:-g++}" && make || exit 1
  else
   "$QM" && make || exit 1
  fi
  cd -
 fi
 if [ "$1" = "wasm" ]; then
  mv "bin/wasm-$arch/release" "$P"
  maketar "$P"
 elif [ "$1" = "android" ]; then
  if [ -d "bin/android-$arch/release" ]; then
   mv "bin/android-$arch/release" "$P"
  elif [ -d "bin/android-$2/release" ]; then
   mv "bin/android-$2/release" "$P"
  else
   mkdir -p "$P"
   if [ -d "bin" ]; then
    find bin -path "*android*" \( -name "*.so" -o -name "*.apk" -o -name "*.aab" \) -exec cp {} "$P/" \;
   fi
  fi
  maketar "$P"
 elif [ "$1" = "linux" ] || [ "$1" = "raspberry" ]; then
  mv bin/linux-$arch/release "$P"
  maketar "$P"
  if { [ "$(uname -m)" = "aarch64" ] && [ "${RUNNER_ARCH:-}" != "ARM64" ]; } || \
     { [ "$(uname -m)" = "x86_64" ] && [ "${RUNNER_ARCH:-}" != "X64" ]; } || \
     { [ "$(uname -m)" != "armv6l" ] && [ "$1" = "raspberry" ] && [ "$2" = "armv6l" ]; }; then
   mkdir -p output
   mv "$P".tar.gz output/.
  fi
 elif [ "$1" = "openbsd" ]; then
  if [ "$2" = "arm64" ]; then
   P="$P"-arm64
  fi
  mv bin/openbsd-$arch/release "$P"
  maketar "$P"
 elif [ "$1" = "freebsd" ]; then
  if [ "$2" = "arm64" ]; then
   P="$P"-arm64
  fi
  mv bin/freebsd-$arch/release "$P"
  maketar "$P"
 fi
 ls -l "$P" || true
 rm -rf "$P"
}

if [ "$1" = "wasm" ] || [ "$1" = "android" ]; then
 :
elif [ $Qtver1 = "6" ]; then
 QM="${QM:-qmake6}"
elif [ $Qtver1 = "5" ]; then
 QM="${QM:-qmake}"
 if ! command -v "$QM" >/dev/null 2>&1; then
  echo 'use qmake-qt5' >&2
  QM=qmake-qt5
 fi
else
 QM="${QM:-qmake}"
fi

# export NO_OPENGL=1
unset JQTSLIM
if [ "$2" != "armv6l" ] && [ "$1" != "wasm" ] ; then
 run "$1" "$2"
fi

export JQTSLIM=1
run "$1" "$2"

if [ "$1" = "linux" ]; then
 cat common.pri | grep "^VERSION" > version.txt
 cat common.pri | grep "^JDLLVER" >> version.txt
fi

./clean.l64 || true

