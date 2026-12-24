#!/bin/sh
# 카트 뼈대 만들기: 자원 생성 → 조립 → build/fcteletext.nes
set -e
cd "$(dirname "$0")/.."
node cart/tools/gen_assets.mjs
cd cart
ca65 -g -I build --bin-include-dir build --bin-include-dir src/snd -o build/main.o src/main.s
ld65 -C build/rainbow.cfg -o build/fcteletext.nes build/main.o -m build/map.txt -Ln build/labels.txt
ls -l build/fcteletext.nes
