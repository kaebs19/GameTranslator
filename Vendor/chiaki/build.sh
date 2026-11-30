#!/bin/bash
# Builds chiaki-ng's Remote Play protocol library for iOS (home network only) as
# GameTranslator/Vendor/CChiaki.xcframework. chiaki-ng is AGPL-3.0: see Vendor/chiaki/README.md.
#
# Needs: Xcode, git, python3 (a venv with protobuf + grpcio-tools is made for the nanopb generator).
# Usage: Vendor/chiaki/build.sh [work-dir]
set -euo pipefail

CHIAKI_COMMIT=43728af2e639fecb8a7af1cd68c29820a40de973
NANOPB_COMMIT=160d4f09e5fabb2b66aa2dea32d4f38ace2c4b3f
JERASURE_COMMIT=505ccb4bc69eee8d7ea40a6089a056b99671134f
GF_COMPLETE_COMMIT=fa54a4670a5705c84abf6c24b92b0cd479625478
MBEDTLS_TAG=mbedtls-2.28.9

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
W="${1:-$(mktemp -d)}"
OUT="$REPO/GameTranslator/Vendor/CChiaki.xcframework"
X="$HERE/extra"

fetch() { # url dir commit
  [ -e "$2/.git" ] || git clone -q "$1" "$2"
  git -C "$2" fetch -q --depth 1 origin "$3" && git -C "$2" checkout -q FETCH_HEAD
}
fetch https://github.com/streetpea/chiaki-ng.git "$W/chiaki-ng" "$CHIAKI_COMMIT"
V="$W/chiaki-ng"
fetch https://github.com/nanopb/nanopb.git "$V/third-party/nanopb" "$NANOPB_COMMIT"
fetch https://github.com/streetpea/jerasure.git "$V/third-party/jerasure" "$JERASURE_COMMIT"
fetch https://github.com/streetpea/gf-complete.git "$V/third-party/gf-complete" "$GF_COMPLETE_COMMIT"
[ -d "$W/mbedtls" ] || git clone -q --depth 1 --branch "$MBEDTLS_TAG" https://github.com/Mbed-TLS/mbedtls.git "$W/mbedtls"
M="$W/mbedtls"

# Protocol buffers (nanopb).
G="$W/gen"; mkdir -p "$G"
[ -x "$W/venv/bin/python" ] || { python3 -m venv "$W/venv"; "$W/venv/bin/pip" -q install protobuf grpcio-tools; }
(cd "$G" && "$W/venv/bin/python" "$V/third-party/nanopb/generator/nanopb_generator.py" -I "$V/lib/protobuf" "$V/lib/protobuf/takion.proto")

SOURCES=()
for f in "$V"/lib/src/*.c; do
  case "$(basename "$f")" in aia.c|aia_openssl.c|ffmpegdecoder.c|pidecoder.c|opusdecoder.c|opusencoder.c) continue;; esac
  SOURCES+=("$f")
done
SOURCES+=("$V/lib/src/remote/rudp.c" "$V/lib/src/remote/rudpsendbuffer.c" "$X/ios_stubs.c" "$G/takion.pb.c")
SOURCES+=("$V/third-party/nanopb/pb_common.c" "$V/third-party/nanopb/pb_encode.c" "$V/third-party/nanopb/pb_decode.c")
for f in gf gf_wgen gf_w4 gf_w8 gf_w16 gf_w32 gf_w64 gf_w128 gf_rand gf_general gf_cpu; do SOURCES+=("$V/third-party/gf-complete/src/$f.c"); done
for f in galois jerasure reed_sol cauchy liberation; do SOURCES+=("$V/third-party/jerasure/src/$f.c"); done
SOURCES+=("$M"/library/*.c)

CFG="$W/cfg"; mkdir -p "$CFG/chiaki"; cp "$X/config.h" "$CFG/chiaki/config.h"
INCLUDES=(-I"$CFG" -I"$X" -I"$V/lib/include" -I"$V/lib/src" -I"$G" -I"$V/third-party/nanopb"
  -I"$V/third-party/gf-complete/include" -I"$V/third-party/jerasure/include" -I"$V/third-party/jerasure/include/jerasure" -I"$M/include")
DEFS=(-DCHIAKI_LIB_ENABLE_MBEDTLS=1 -DPB_C99_STATIC_ASSERT -DPB_FIELD_32BIT -D_GNU_SOURCE)

B="$W/build"; rm -rf "$B"; mkdir -p "$B"
build_slice() { # name target sdk
  local objs=() i=0 failed=0
  mkdir -p "$B/$1"
  for src in "${SOURCES[@]}"; do
    local obj="$B/$1/$i-$(basename "${src%.c}").o"; i=$((i+1))
    xcrun -sdk "$3" clang -target "$2" -O2 -std=gnu11 -w "${DEFS[@]}" "${INCLUDES[@]}" -c "$src" -o "$obj" &
    objs+=("$obj")
    if (( i % 16 == 0 )); then wait || failed=1; fi
  done
  wait || failed=1
  for o in "${objs[@]}"; do [ -f "$o" ] || { echo "not built: $o" >&2; failed=1; }; done
  (( failed == 0 )) || exit 1
  printf '%s\n' "${objs[@]}" > "$B/$1.list"
}
build_slice device arm64-apple-ios18.0 iphoneos
build_slice sim-arm64 arm64-apple-ios18.0-simulator iphonesimulator
build_slice sim-x86 x86_64-apple-ios18.0-simulator iphonesimulator
xcrun libtool -static -no_warning_for_no_symbols -o "$B/device.a" -filelist "$B/device.list"
cat "$B/sim-arm64.list" "$B/sim-x86.list" > "$B/sim.list"
xcrun libtool -static -no_warning_for_no_symbols -o "$B/sim.a" -filelist "$B/sim.list"

H="$B/headers"; mkdir -p "$H/chiaki/remote"
cp "$V"/lib/include/chiaki/*.h "$H/chiaki/"; cp "$V"/lib/include/chiaki/remote/*.h "$H/chiaki/remote/"
cp "$X/config.h" "$H/chiaki/config.h"; cp "$G/takion.pb.h" "$V"/third-party/nanopb/pb*.h "$H/"
cp "$X/CChiaki.h" "$X/module.modulemap" "$H/"
# chiaki/ecdh.h includes mbedtls headers when CHIAKI_LIB_ENABLE_MBEDTLS is set (as it is for the library).
cp -R "$M/include/mbedtls" "$H/"
rm -rf "$OUT"
xcodebuild -create-xcframework -library "$B/device.a" -headers "$H" -library "$B/sim.a" -headers "$H" -output "$OUT"
echo "Built $OUT"
