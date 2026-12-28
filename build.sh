#!/bin/bash
# Builds the web game's engine, docs/redeye.wasm, from the same Swift the iPhone app uses
# (ios/Redeye/Redeye/Core, Map and Art) plus the two files in this folder.
#
# Needs the SwiftWasm 5.10 toolchain, with its swiftc first on your PATH: https://swiftwasm.org
# If binaryen's wasm-opt is installed too, the result is shrunk from about 18 MB to about 9 MB.
set -e
cd "$(dirname "$0")/.."
APP=ios/Redeye/Redeye
OUT=docs/redeye.wasm
RAW="$(mktemp -d)/redeye-raw.wasm"

EXPORTS=""
for name in rd_alloc rd_free rd_out rd_out_len rd_floats rd_sat_ptr rd_sat_w rd_sat_h rd_boot rd_texture \
            rd_sat rd_map rd_hero rd_sun_lon rd_pick rd_turn rd_dump rd_load rd_call; do
  EXPORTS="$EXPORTS -Xlinker --export=$name"
done

swiftc -target wasm32-unknown-wasi -parse-as-library -Osize -wmo \
  -Xclang-linker -mexec-model=reactor $EXPORTS \
  -Xlinker --strip-all -Xlinker -z -Xlinker stack-size=4194304 \
  $APP/Core/*.swift $APP/Map/*.swift $APP/Art/*.swift bridge/Bridge.swift bridge/Views.swift \
  -o "$RAW"

if command -v wasm-opt >/dev/null 2>&1; then
  wasm-opt -Oz --strip-debug --strip-producers "$RAW" -o "$OUT"
else
  cp "$RAW" "$OUT"
  echo "wasm-opt was not found, so $OUT has not been shrunk. It works the same."
fi
ls -l "$OUT"
