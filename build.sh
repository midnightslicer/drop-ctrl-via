#!/bin/bash
# Build VIA firmware for the original Drop CTRL. Never touches the keyboard.
# Everything downloaded lands in .build/, so removing that folder undoes it all.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

# 0.26.11 is the last QMK release that supports this board.
QMK_TAG=0.26.11
QMK_COMMIT=3d4da6de29c8635c9cd232ce456d8fec8d31921b
MDLOADER_COMMIT=c4d56b478da8a061231d1992a263a8a1ae5873c6
GCC=arm-gnu-toolchain-13.3.rel1-x86_64-arm-none-eabi
GCC_SHA256=95c011cee430e64dd6087c75c800f04b9c49832cc1000127a92a97f9c8d83af4
GCC_URL=https://developer.arm.com/-/media/Files/downloads/gnu/13.3.rel1/binrel/$GCC.tar.xz

root=$PWD
build=$root/.build
mkdir -p "$build/dl" out

if [[ ! -x $build/toolchain/bin/arm-none-eabi-gcc ]]; then
  [[ -f $build/dl/$GCC.tar.xz ]] || curl -fL -o "$build/dl/$GCC.tar.xz" "$GCC_URL"
  echo "$GCC_SHA256  $build/dl/$GCC.tar.xz" | sha256sum -c -
  mkdir -p "$build/toolchain"
  tar -xf "$build/dl/$GCC.tar.xz" -C "$build/toolchain" --strip-components=1
fi

if [[ ! -d $build/qmk ]]; then
  git -c advice.detachedHead=false clone -q --depth 1 --branch "$QMK_TAG" https://github.com/qmk/qmk_firmware "$build/qmk"
  git -C "$build/qmk" submodule update -q --init --depth 1 lib/printf
fi
[[ $(git -C "$build/qmk" rev-parse HEAD) == "$QMK_COMMIT" ]] || { echo "Unexpected QMK commit" >&2; exit 1; }

if [[ ! -d $build/mdloader ]]; then
  git clone -q https://github.com/Massdrop/mdloader "$build/mdloader"
  git -C "$build/mdloader" -c advice.detachedHead=false checkout -q "$MDLOADER_COMMIT"
fi
# Large reads arrive as many USB packets, and Linux can hand them over out of order,
# which silently corrupts backups. Asking for less than one packet avoids that.
if ! grep -q '^#define READ_SIZE 32$' "$build/mdloader/mdloader_unix.c"; then
  sed -i 's/^#define READ_SIZE .*/#define READ_SIZE 32/' "$build/mdloader/mdloader_unix.c"
  grep -q '^#define READ_SIZE 32$' "$build/mdloader/mdloader_unix.c" || { echo "Could not patch mdloader" >&2; exit 1; }
  rm -rf "$build/mdloader/build"
fi
[[ -x $build/mdloader/build/mdloader ]] || make -C "$build/mdloader"

if [[ ! -x $build/venv/bin/qmk ]]; then
  uv venv -q --python 3.12 "$build/venv"
  uv pip install -q --python "$build/venv/bin/python" qmk -r "$build/qmk/requirements.txt"
fi

keymap=$build/qmk/keyboards/massdrop/ctrl/keymaps/via
mkdir -p "$keymap"
cp firmware/keymap/* "$keymap/"

export PATH="$build/venv/bin:$build/toolchain/bin:$PATH" QMK_HOME="$build/qmk"
make -C "$build/qmk" SKIP_GIT=yes massdrop/ctrl:via

arm-none-eabi-objcopy -O binary "$build/qmk/.build/massdrop_ctrl_via.elf" out/drop-ctrl-via.bin
arm-none-eabi-size "$build/qmk/.build/massdrop_ctrl_via.elf"
sha256sum out/drop-ctrl-via.bin
