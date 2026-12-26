# 創刊号 683 그림 「計器盤」 212×148 (12/26: 테두리 없앤 자리까지, 제호를 크게) — 레트로 잡지 표지 + 방송국 계기판
# 화면 위치 (22,38): 8×8칸 경계는 그림 안에서 x·y ≡ 2 (mod 8)
# 문자방송 8색, 8×8칸마다 검정 + 3색, 조합은 {파랑·흰·노랑} {파랑·흰·시안} {파랑·흰·빨강} {파랑·흰·초록} 4개만
import math, sys
from PIL import Image

W, H = 212, 148
OX, OY = 2, 2            # 화면 8×8칸 경계까지의 어긋남
DX, DY = 0, 0            # 지금 그리는 부분의 옮김
C = {'K': (0, 0, 0), 'B': (0, 88, 248), 'R': (248, 56, 0), 'M': (216, 0, 204), 'G': (0, 184, 0),
     'C': (0, 232, 216), 'Y': (248, 216, 0), 'W': (252, 252, 252)}
COMBOS = [set('BWY'), set('BWC'), set('BWR'), set('BWG')]
im = [['K'] * W for _ in range(H)]

def px(x, y, c):
    x += DX; y += DY
    if 0 <= x < W and 0 <= y < H: im[y][x] = c
def rect(x0, y0, x1, y1, c):          # 끝점 포함
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1): px(x, y, c)
def frame(x0, y0, x1, y1, c):
    for x in range(x0, x1 + 1): px(x, y0, c); px(x, y1, c)
    for y in range(y0, y1 + 1): px(x0, y, c); px(x1, y, c)
def disc(cx, cy, r, c):
    for y in range(-r, r + 1):
        for x in range(-r, r + 1):
            if x * x + y * y <= r * r + r * 0.6: px(cx + x, cy + y, c)
def ring(cx, cy, r, c):
    for y in range(-r - 1, r + 2):
        for x in range(-r - 1, r + 2):
            d = math.hypot(x, y)
            if r - 0.5 <= d < r + 0.5: px(cx + x, cy + y, c)
def line(x0, y0, x1, y1, c):
    n = max(abs(x1 - x0), abs(y1 - y0), 1)
    for i in range(n + 1):
        px(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), c)

# 3×5 글꼴
F = {
 'A': '010101111101101', 'B': '110101110101110', 'C': '011100100100011', 'D': '110101101101110',
 'E': '111100110100111', 'F': '111100110100100', 'G': '011100101101011', 'H': '101101111101101',
 'I': '111010010010111', 'K': '101101110101101', 'L': '100100100100111', 'M': '101111111101101',
 'N': '110101101101101', 'O': '010101101101010', 'P': '110101110100100', 'Q': '010101101110011',
 'R': '110101110101101', 'S': '011100010001110', 'T': '111010010010010', 'U': '101101101101111',
 'V': '101101101101010', 'W': '101101111111101', 'X': '101101010101101', 'Y': '101101010010010', 'Z': '111001010100111', 'J': '001001001101010',
 '0': '111101101101111', '1': '010110010010111', '2': '110001010100111', '3': '110001010001110',
 '4': '101101111001001', '5': '111100110001110', '6': '011100111101111', '7': '111001010010010',
 '8': '111101111101111', '9': '111101111001110', '.': '000000000000010', '-': '000000111000000',
 '/': '001001010100100', ' ': '000000000000000', ':': '000010000010000',
}
def text(x, y, s, c, scale=1):
    for ch in s:
        g = F[ch]
        for i, b in enumerate(g):
            if b == '1': rect(x + (i % 3) * scale, y + (i // 3) * scale, x + (i % 3) * scale + scale - 1, y + (i // 3) * scale + scale - 1, c)
        x += 4 * scale

# 7세그먼트 (가로 w, 세로 h, 굵기 2)
SEG = {'0': 'abcdef', '1': 'bc', '2': 'abged', '3': 'abgcd', '4': 'fgbc', '5': 'afgcd', '6': 'afgedc', '7': 'abc', '8': 'abcdefg', '9': 'abcdfg'}
def seg7(x, y, d, c, w=10, h=17, off=None):
    m = h // 2
    S = {'a': (x + 2, y, x + w - 3, y + 1), 'g': (x + 2, y + m - 1, x + w - 3, y + m), 'd': (x + 2, y + h - 2, x + w - 3, y + h - 1),
         'f': (x, y + 2, x + 1, y + m - 2), 'b': (x + w - 2, y + 2, x + w - 1, y + m - 2),
         'e': (x, y + m + 1, x + 1, y + h - 3), 'c': (x + w - 2, y + m + 1, x + w - 1, y + h - 3)}
    for k, r in S.items():
        if k in SEG[d]: rect(*r, c)
        elif off: rect(*r, off)

# ---------------------------------------------------------------- 바탕: 파랑 패널
rect(0, 0, W - 1, H - 1, 'B')

# ---------------------------------------------------------------- 머리: 로고 「mmでんぱ帳」 (전대물풍: 기울어진 빨강 mm + 노랑 손글씨) y 0-23
from PIL import ImageFont, ImageDraw, ImageFilter
import os
HERE = os.path.dirname(os.path.abspath(__file__))
def _render(text, font, size, shear):
    S = 8; f = ImageFont.truetype(os.path.join(HERE, font), size * S)
    g = Image.new('L', (size * S * len(text) * 2, size * S * 2), 0)
    ImageDraw.Draw(g).text((size * S // 2, size * S // 3), text, font=f, fill=255)
    w, h = g.size
    g = g.transform((w + int(h * abs(shear)), h), Image.AFFINE, (1, shear, -h * shear if shear < 0 else 0, 0, 1, 0), Image.BICUBIC)
    return g.crop(g.getbbox())
def _put(g, x0, y0, col, thr):
    for y in range(g.size[1]):
        for x in range(g.size[0]):
            if g.getpixel((x, y)) > thr: px(x0 + x, y0 + y, col)
rect(0, 0, W - 1, 1, 'W')
g = _render('mm', 'dela-gothic-one_latin.ttf', 48, -0.5)                # Dela Gothic One (SIL OFL)
mm = g.resize((round(g.size[0] * 27 / g.size[1] * 0.62), 27), Image.LANCZOS)
g = _render('でんぱ帳', 'yusei-magic_subset.ttf', 40, -0.10)              # Yusei Magic (SIL OFL)
den = g.resize((round(g.size[0] * 23 / g.size[1]), 23), Image.LANCZOS)
den_b = den.filter(ImageFilter.MaxFilter(3))                             # 굵게(작은 화면에서 「帳」 획이 뭉개지지 않게)
_put(mm.filter(ImageFilter.MaxFilter(3)), 3, 2, 'W', 60)                # 흰 테두리
_put(mm, 4, 3, 'R', 110)
dx = 4 + mm.size[0] - 3
_put(den_b, dx + 1, 7, 'K', 140)                                        # 검은 그림자
_put(den, dx, 6, 'Y', 90)
# 오른쪽: 호수 7세그 (검은 창, 노랑)
rect(159, 3, 208, 26, 'K'); frame(158, 2, 209, 27, 'W')
text(162, 5, 'NO', 'Y'); text(162, 20, '2027', 'W')
seg7(180, 6, '0', 'Y', 12, 18); seg7(195, 6, '1', 'Y', 12, 18)
rect(0, 30, W - 1, 31, 'Y')                   # 노란 띠
DX, DY = 2, 6                                  # 아래 판들: 가운데로·띠 아래로


# ---------------------------------------------------------------- 왼쪽: 바늘 계기 2개 (빨강) x 0-79
def meter(cx, cy, val, label):
    rect(cx - 18, cy - 17, cx + 17, cy + 10, 'W')
    frame(cx - 19, cy - 18, cx + 18, cy + 11, 'K')
    for i in range(11):                         # 눈금 -60°~+60°
        a = math.radians(-60 + 12 * i)
        r0, r1 = (11, 15) if i % 5 == 0 else (13, 15)
        line(cx + round(math.sin(a) * r0), cy - round(math.cos(a) * r0), cx + round(math.sin(a) * r1), cy - round(math.cos(a) * r1), 'R' if i >= 9 else 'K')
    for t in range(48, 61):                     # 빨간 구역 호
        a = math.radians(t); px(cx + round(math.sin(a) * 15), cy - round(math.cos(a) * 15), 'R')
    a = math.radians(-60 + 120 * val)
    line(cx, cy + 4, cx + round(math.sin(a) * 13), cy + 4 - round(math.cos(a) * 17), 'R')
    disc(cx, cy + 5, 2, 'K')
    text(cx - len(label) * 2, cy + 14, label, 'W')
meter(57, 46, 0.78, 'SIG')
# 계기 아래: 손잡이 2개 + 빨간 LED
for i, x in enumerate([46, 68]):
    disc(x, 92, 6, 'W'); ring(x, 92, 6, 'K')
    a = math.radians(-120 + 70 * i)
    line(x, 92, x + round(math.sin(a) * 5), 92 - round(math.cos(a) * 5), 'K')
    disc(x, 103, 1, 'R' if i == 0 else 'K')
text(36, 74, 'LEVEL', 'W'); text(61, 74, 'TUNE', 'W')

# ---------------------------------------------------------------- 가운데: 오실로스코프 (시안) x 88-143
rect(86, 30, 145, 99, 'W'); frame(85, 29, 146, 100, 'K')
rect(90, 34, 141, 89, 'K')
for gx in range(90, 142, 8):
    for gy in range(34, 90, 2): px(gx, gy, 'C')
for gy in range(34, 90, 8):
    for gx in range(90, 142, 2): px(gx, gy, 'C')
prev = None
for x in range(90, 142):                       # 파형
    t = (x - 90) / 51
    y = 60 - round(math.sin(t * math.pi * 5) * 20 * math.exp(-1.6 * t))
    if prev: line(x - 1, prev, x, y, 'W')
    prev = y
text(90, 92, 'CH1', 'B'); text(106, 92, 'AUTO', 'B'); disc(138, 94, 2, 'C')

# ---------------------------------------------------------------- 오른쪽: 램프 6개 (초록) x 152-207
rect(152, 30, 205, 99, 'K'); frame(151, 29, 206, 100, 'W')
names = ['CLK', 'WX', 'TRN', 'EQ', 'TWR', 'MUS']
for i, n in enumerate(names):
    cx = 162 + (i % 3) * 17; cy = 44 + (i // 3) * 30
    disc(cx, cy, 5, 'G' if i != 2 else 'B')     # 하나는 꺼진 램프(파랑) — 계기판다운 흐트러짐
    px(cx - 2, cy - 2, 'W'); px(cx - 1, cy - 3, 'W')
    text(cx - len(n) * 2 + 1, cy + 9, n, 'W')

# ---------------------------------------------------------------- 아래: 페이더 + VU (노랑) y 112-143
DX, DY = 0, 0
rect(0, 110, W - 1, 110, 'W')
DX, DY = 2, 4
caps = [6, 14, 10, 4, 16, 12]
for i, h in enumerate(caps):
    x = 43 + i * 11
    rect(x, 114, x + 1, 139, 'K')
    for ty in range(116, 140, 6): px(x - 2, ty, 'W'); px(x + 3, ty, 'W')
    y = 114 + h
    rect(x - 3, y, x + 4, y + 4, 'W'); rect(x - 3, y + 2, x + 4, y + 2, 'K')
# VU (검은 창에 노랑 막대 두 줄)
rect(112, 112, 205, 141, 'K'); frame(111, 111, 206, 142, 'W')
text(116, 115, 'L', 'W'); text(116, 131, 'R', 'W')
for row, n in ((114, 15), (130, 11)):
    for k in range(18):
        x = 122 + k * 4 + (k // 6) * 4
        if x > 200: break
        rect(x, row, x + 2, row + 8, 'Y' if k < n else 'B')

# ---------------------------------------------------------------- 왼쪽 세로 붓글씨 「祝創刊」 (흰 종이띠 + 먹 + 붉은 낙관)
from PIL import ImageFont, ImageDraw
import os
FONT = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'yuji-boku_subset.ttf')   # Yuji Boku (SIL OFL)
DX, DY = 2, 0
rect(3, 35, 29, 144, 'W')
rect(30, 36, 30, 145, 'K'); rect(4, 145, 30, 145, 'K')        # 그림자
def brush(ch, cx, y0, size):
    S = 8; big = Image.new('L', (size * S + 40, size * S + 40), 255)
    ImageDraw.Draw(big).text((20, 20), ch, font=ImageFont.truetype(FONT, size * S), fill=0, stroke_width=S // 4, stroke_fill=0)
    bb = big.point(lambda v: 255 if v < 128 else 0).getbbox()
    g = big.crop(bb); w, h = g.size; k = size / max(w, h)
    g = g.resize((max(1, round(w * k)), max(1, round(h * k))), Image.LANCZOS)
    for y in range(g.size[1]):
        for x in range(g.size[0]):
            if g.getpixel((x, y)) < 110: px(cx - g.size[0] // 2 + x, y0 + y, 'K')
for i, ch in enumerate('祝創刊'):
    brush(ch, 16, 39 + i * 31, 25)
# 낙관(붉은 도장)
rect(11, 132, 21, 142, 'R'); frame(12, 133, 20, 141, 'W'); rect(14, 135, 18, 135, 'W'); rect(16, 135, 16, 139, 'W'); rect(14, 139, 18, 139, 'W')
DX, DY = 0, 0

# ---------------------------------------------------------------- 8×8칸 색 맞추기
def nearest_in(c, allow):
    if c in allow or c == 'K': return c
    return 'W' if 'W' in allow else sorted(allow)[0]
bad = 0
for ty in range(OY - 8, H, 8):
    for tx in range(OX - 8, W, 8):
        cnt = {}
        cells = [(x, y) for y in range(max(0, ty), min(H, ty + 8)) for x in range(max(0, tx), min(W, tx + 8))]
        for x, y in cells:
                c = im[y][x]
                if c != 'K': cnt[c] = cnt.get(c, 0) + 1
        best = max(COMBOS, key=lambda s: sum(v for k, v in cnt.items() if k in s))
        for x, y in cells:
                n = nearest_in(im[y][x], best)
                if n != im[y][x]: bad += 1; im[y][x] = n
print('바꾼 점', bad, file=sys.stderr)

out = Image.new('RGB', (W, H))
out.putdata([C[c] for row in im for c in row])
out.save(sys.argv[1])
