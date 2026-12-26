#!/usr/bin/env python3
import os
# 모듈 뱅크 사이 직접 호출 검사: jsr/jmp 대상이 코어(CODE·RODATA)도, 같은 모듈도 아니면 경고 (FAR 로 불러야 함)
import re,glob,os,sys
SRC=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','src')
CORE={'CODE','RODATA','VECTORS','HEADER'}
DATA={'BSS','ZEROPAGE','WRAM'}
defs={}; uses=[]
files=sorted(glob.glob(SRC+'/*.s'))+[os.path.join(SRC,'..',os.environ.get('B','build'),'assets.s')]
for f in files:
    if not os.path.exists(f): continue
    seg='CODE'
    for n,l in enumerate(open(f,encoding='utf-8',errors='replace'),1):
        code=l.split(';')[0]
        m=re.match(r'\s*\.segment\s+"(\w+)"',code)
        if m: seg=m.group(1); continue
        m=re.match(r'^([A-Za-z_][\w]*):',code)
        if m: defs.setdefault(m.group(1),seg)
        m=re.match(r'^([A-Za-z_][\w]*)\s*(=|\.set)',code)
        if m: defs.setdefault(m.group(1),'CONST')
        m=re.match(r'\s+([a-z]{3})\s+#?[<>]?\(?([A-Za-z_][\w]*)',code)
        if m and m.group(1) not in ('far',): uses.append((f,n,seg,m.group(2),l.strip()))
bad=0
for f,n,seg,t,l in uses:
    ts=defs.get(t)
    if ts is None or ts in CORE or ts=='CONST' or ts in DATA or ts in ('ASSETS','UIDATA') or re.match(r'BANK\d+$',ts): continue  # 페이지 뱅크($8000)·자원은 늘 보이는 창
    if seg in CORE and ts not in CORE:
        # 코어에서 모듈 직접 호출: 그 모듈이 늘 꽂혀 있다고 가정한 곳일 수 있음
        print(f'[코어→{ts}] {os.path.basename(f)}:{n}: {l}'); bad+=1; continue
    if ts!=seg:
        print(f'[{seg}→{ts}] {os.path.basename(f)}:{n}: {l}'); bad+=1
print('문제', bad)
