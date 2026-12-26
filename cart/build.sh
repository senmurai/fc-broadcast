#!/bin/sh
# 카트 만들기(12/27): 일본어판(앞 256KB) + 한국어판(뒤 256KB) → build/fcteletext.nes (512KB)
#  판마다 자원 생성 → 조립. 일본어판만: ONLY=ja ./build.sh
set -e
cd "$(dirname "$0")/.."
one() {   # $1 = 언어, $2 = 16K 뱅크 시작, $3 = 폴더
  FC_LANG=$1 BANK_BASE=$2 TOTAL_16K=${TOT:-32} OUT=cart/$3 node cart/tools/gen_assets.mjs
  ( cd cart
    ca65 -g -I $3 --bin-include-dir $3 --bin-include-dir src/snd -o $3/main.o src/main.s
    ld65 -C $3/rainbow.cfg -o $3/image.nes $3/main.o -m $3/map.txt -Ln $3/labels.txt
    B=$3 python3 tools/check_banks.py | tail -1 )
}
[ "$ONLY" = ja ] && TOT=16
one ja 0 build
[ "$ONLY" = ja ] || one ko 16 build_ko
cd cart
if [ "$ONLY" = ja ]; then cp build/image.nes build/fcteletext.nes
else python3 - <<'PY'
a = open('build/image.nes', 'rb').read(); b = open('build_ko/image.nes', 'rb').read()
assert len(a) == 16 + 262144 and len(b) == 16 + 262144, (len(a), len(b))
open('build/fcteletext.nes', 'wb').write(a + b[16:])   # 머리(512KB)는 일본어판 것
PY
fi
ls -l build/fcteletext.nes
