#!/usr/bin/env bash
# Build the wasm game into build/web. Pass --size for the shipping build.
set -euo pipefail
cd "$(dirname "$0")/.."
opt=speed
[[ "${1:-}" == "--size" ]] && opt=size
mkdir -p build/web
odin build src/web -collection:ptb=. -target:js_wasm32 -out:build/web/game.wasm -o:$opt -vet-shadowing -vet-unused
cp "$(odin root)/core/sys/wasm/js/odin.js" web/lootlocker.js build/web/
id="$(cat build/web/game.wasm web/index.html | sha1sum | cut -c1-10)"
sed "s/__BUILD__/$id/g" web/index.html > build/web/index.html
cp assets/font/m5x7.png build/web/font.png
echo "built build/web ($opt)"
