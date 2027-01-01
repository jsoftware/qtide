#!/bin/sh
set -evx

sudo dpkg --add-architecture armhf
sudo apt-get update -y
# sudo apt-get upgrade -y
sudo apt-get install -y build-essential libc6-dev autoconf automake libtool gdb gdb-multiarch
if [ "$(uname -m)" = "x86_64" ]; then
  sudo apt-get install -y gcc-multilib
fi
sudo apt-get install -y libomp5-14 libopenblas0-pthread
sudo apt-get install -y linux-libc-dev-armhf-cross libc6-dev-armhf-cross libc6-armhf-cross gcc-arm-linux-gnueabihf g++-arm-linux-gnueabihf
sudo apt-get install -y libc6:armhf libstdc++6:armhf libc6-dev:armhf

if command -v apt-cache >/dev/null 2>&1 && apt-cache show libqt6core6t64 >/dev/null 2>&1; then
  sudo apt-get install -y --no-install-recommends \
    libqt6core6t64 \
    libqt6gui6t64 \
    libqt6widgets6t64 \
    libqt6network6t64 || true
fi

# Register any non-standard Qt 6 library directory if present outside default ld.so paths
for qt_lib_dir in /opt/Qt/*/gcc_arm64/lib /usr/local/Qt/*/gcc_arm64/lib; do
  if [ -d "$qt_lib_dir" ]; then
    echo "$qt_lib_dir" | sudo tee /etc/ld.so.conf.d/jqt-qt6.conf >/dev/null
  fi
done

if command -v ldconfig >/dev/null 2>&1; then
  sudo ldconfig || true
  ldconfig -p | grep -E 'libQt6Core|libpulse' || true
fi

if ! grep -q '^fr_FR\.UTF-8 UTF-8' /etc/locale.gen 2>/dev/null; then
  echo "fr_FR.UTF-8 UTF-8" | sudo tee -a /etc/locale.gen
fi
sudo locale-gen

clang --version || true
gcc --version
arm-linux-gnueabihf-gcc --version

