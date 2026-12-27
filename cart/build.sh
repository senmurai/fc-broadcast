#!/bin/sh
# 카트 만들기(12/27): 일본어판(앞 256KB) + 한국어판(뒤 256KB) → build/fcteletext.nes (512KB)
#  판마다 자원 생성 → 조립. 일본어판만: ONLY=ja ./build.sh
#  뱅크 채우기 한도(PACK_LIMIT)는 크게 잡아 보고 넘치면 줄여 다시(크기 어림이 실제보다 큼)
set -e
cd "$(dirname "$0")/.."
one() {   # $1 = 언어, $2 = 16K 뱅크 시작, $3 = 폴더
  for L in 19500 18500 17500 16300; do
    PACK_LIMIT=$L FC_LANG=$1 BANK_BASE=$2 TOTAL_16K=${TOT:-32} OUT=cart/$3 node cart/tools/gen_assets.mjs > cart/$3.log
    if ( cd cart && ca65 -g -I $3 --bin-include-dir $3 --bin-include-dir src/snd -o $3/main.o src/main.s \
         && ld65 -C $3/rainbow.cfg -o $3/image.nes $3/main.o -m $3/map.txt -Ln $3/labels.txt 2> $3/ld.err ); then
      echo "$1: 뱅크 한도 $L"; break
    fi
    grep -q "overflows memory area 'BANK" cart/$3/ld.err || { cat cart/$3/ld.err; exit 1; }
  done
  ( cd cart && B=$3 python3 tools/check_banks.py | tail -1 )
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
