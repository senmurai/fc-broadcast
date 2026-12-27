.macpack longbranch
; =====================================================================
;  FC 文字放送 — 카트 뼈대 (Rainbow mapper 682)
;  지금 하는 일:
;   - gen_assets.mjs 가 만든 페이지 표(100 메뉴·주제 페이지·681~683)를 ROM에서 읽어 그리기
;   - 머리줄(2~3행)·바닥줄(26~27행), 날짜·시각, 전파 아이콘
;   - ↑↓ 커서, A 들어가기, B 위 페이지(주제 → 100), ←→ 주제 차례로
;   - 받기(net.s): 켤 때·30분마다·SELECT 로 SNTP 시각 + manifest + 바뀐 680~683(기념일 판 포함)
;     받은 페이지는 PRG-RAM 에 두고 ROM 판 대신 그린다. 실패하면 30초→1분→2분→5분 뒤 다시
;  아직: 실시간 페이지(.rt), 전광판, 계산 페이지
;  타일 배치(CHR-RAM 32KB, Background Extended Mode = 타일마다 4K 뱅크):
;   뱅크 2(타일 512~767) = 지금 페이지의 머리줄·바닥줄
;   뱅크 3(타일 768~1023) = UI(숫자·아이콘·알림 글), 1023 = 커서(스프라이트)
;   뱅크 4~7(타일 1024~2047) = 지금 페이지 본문
; =====================================================================

PPUCTRL   = $2000
PPUMASK   = $2001
PPUSTATUS = $2002
OAMADDR   = $2003
PPUSCROLL = $2005
PPUADDR   = $2006
PPUDATA   = $2007
OAMDMA    = $4014
JOY1      = $4016
JOY2      = $4017

PRG_MODE  = $4100
PRG8_HI   = $4108
PRG8_LO   = $4118
PRGC_HI   = $410C
PRGC_LO   = $411C
PRGE_HI   = $410E
PRGE_LO   = $411E
FPGA_BANK = $4115
CHR_CTRL  = $4120
CHR0_HI   = $4130
CHR1_HI   = $4131
CHR0_LO   = $4140          ; PPU $0000-$0FFF 4K 뱅크(쓰기용 창)
CHR1_LO   = $4141          ; PPU $1000-$1FFF 4K 뱅크(스프라이트)
NT0_BANK  = $4126
NT0_CTRL  = $412A
EXT       = $5000          ; FPGA-RAM 첫 1K = $2000 네임테이블의 확장 속성

TEST_PAD = $07F0
BTN_A = $80
BTN_B = $40
BTN_SELECT = $20
BTN_START = $10
BTN_UP = $08
BTN_DOWN = $04
BTN_LEFT = $02
BTN_RIGHT = $01

.include "prg.inc"
.include "lang.inc"          ; LANGS("ja"/"ko"), BASE16(이 판의 16K 뱅크 시작), LANG_ID (gen_assets.mjs)
.segment "HEADER"
  .byte "NES", $1A
  .byte PRG_16K            ; PRG-ROM 16KB 단위(gen_assets.mjs 가 정함)
  .byte 0                  ; CHR-ROM 없음(CHR-RAM)
  .byte $A0                ; 매퍼 682 아래 4비트(A)
  .byte $A8                ; 매퍼 다음 4비트(A) + NES 2.0
  .byte $02                ; 매퍼 위 4비트(2)
  .byte $00
  .byte $0C                ; PRG-RAM 256KB (받은 페이지 16KB × 16)
  .byte $09                ; CHR-RAM 32KB
  .byte $00                ; NTSC
  .byte $00, $00, $00

.segment "ZEROPAGE"
ptr:      .res 2
src:      .res 2
cnt:      .res 2
tmp:      .res 2
pidx:     .res 1           ; 지금 페이지(표 번호)
sel:      .res 1
nlinks:   .res 1
rx_fr:    .res 1           ; 받는 중 아이콘 프레임
menu_from: .res 1           ; B 로 메뉴에 돌아올 때 직전 주제(idx), $FF = 없음
pad:      .res 1
padold:   .res 1
padnew:   .res 1
nmi_ready:.res 1
frames:   .res 1
secs:     .res 1
min:      .res 1
hour:     .res 1
note:     .res 1           ; $FF = 없음
note_t:   .res 1
note_next:.res 1
sig:      .res 1           ; 0 정상 1 끊김 2 받는 중
upd:      .res 1           ; bit0 시각 bit1 머리줄 알림 bit2 바닥줄
day_m:    .res 1
day_d:    .res 1
nmi_count:.res 1
ttmp:     .res 1
alt_ofs:  .res 2           ; 확장 속성 위치 $5000 + y*32
act:      .res 1
nmi_pad:  .res 1
nmi_prev: .res 1
pad_latch:.res 1           ; 지금 나누어 주는 중인 한 프레임 분
pq_r:     .res 1
pq_w:     .res 1
nmi_pad2: .res 1
nmi_prev2:.res 1
pad_latch2:.res 1
padnew2:  .res 1
ent_vis:  .res 1
kq_lim:   .res 1
ch_dirty0:.res 1
kq_t:     .res 2           ; 머리줄 P 번호 자리(1~3열)를 ent_nt 로 씀           ; 0 = 고르기 전(게이트 페이지), 1 = 커서 움직임

.segment "BSS"
oam:      .res 256         ; $0300 (DMA 페이지 3)
pq_buf:   .res 8           ; 컨트롤러 1P 누름 고리
links:    .res 64          ; x, y, 페이지(16비트) × 16
time_nt:  .res 24          ; 18~29열 × 위/아래
head_nt:  .res 26          ; 5~17열 × 위/아래
head_ext: .res 26
foot_nt:  .res 64
foot_ext: .res 64
alt_nt:   .res 64          ; 고르기 전·뒤로 바뀌는 본문 두 줄
alt_ext:  .res 64
alt_ppu:  .res 2           ; 네임테이블 주소(위, 아래 바이트)

.segment "ZEROPAGE"
far_vec:  .res 2
.segment "BSS"
far_a:    .res 1
far_p:    .res 1
far_bk:   .res 1
cur_c:    .res 1           ; 지금 $C000 에 있는 모듈(8K 뱅크 번호)

; 다른 모듈(8K, $C000)의 루틴 부르기. A 는 넘기고 돌려받음, X·Y 그대로, 돌아온 C·Z 도 그대로
.macro FAR target
  sta far_a
  lda #<target
  sta far_vec
  lda #>target
  sta far_vec+1
  lda #<.bank(target)
  sta far_bk
  jsr far_call
.endmacro

.segment "CODE"
.include "assets.s"
.segment "CODE"
.include "net.s"
.segment "CODE"
.include "wx.s"
.segment "CODE"
.include "text.s"
.segment "CODE"
.include "quake.s"
.segment "CODE"
.include "idle.s"
.segment "CODE"
.include "rle.s"
.segment "CODE"
.include "mic.s"
.segment "CODE"
.include "lang.s"
.segment "CODE"
.include "region.s"
.segment "CODE"
.include "fortune.s"
.segment "CODE"
.include "status.s"
.segment "CODE"
.include "alarm.s"
.segment "CODE"
.include "garbage.s"
.segment "CODE"
.include "board.s"
.segment "CODE"
.include "wifi.s"
.segment "CODE"
.include "teleko.s"
.segment "CODE"
.include "music.s"
.segment "CODE"
.include "nav.s"
.segment "CODE"
.include "ent.s"
.segment "CODE"
.include "kana.s"
.if LANG_KO
.segment "CODE"
.include "hangul.s"          ; 한국어판 伝言板 한글 조각 글꼴·자모 조합
.endif
.segment "CODE"
.include "oyasumi.s"
.segment "CODE"
.include "vc.s"
.include "song.s"          ; 받은 곡 저장·듣기(660·661)
.segment "CODE"
.if TRAFFIC
.include "traffic.s"       ; 300 交通(떼어낼 수 있게 따로)
.endif
.segment "CODE"
.segment "CODE"
.segment "CODE"

spr_tiles: .byte $38,$44,$82,$92,$82,$44,$38,$00, $38,$44,$82,$92,$82,$44,$38,$00   ; 고리(색 3)
  .byte $00,$00,$38,$38,$38,$00,$00,$00, $00,$00,$00,$00,$00,$00,$00,$00   ; 점(색 1)
cursor_tile:.byte $80,$C0,$E0,$F0,$E0,$C0,$80,$00, $00,$00,$00,$00,$00,$00,$00,$00
spr_pal:  .byte $0F,$28,$30,$16, $0F,$30,$16,$28, $0F,$2A,$2A,$2A, $0F,$24,$24,$24   ; 2 = 초록, 3 = 마젠타(音楽室 미터)

; ---------------------------------------------------------------------
reset:
  sei
  cld
  ldx #$40
  stx $4017
  ldx #$FF
  txs
  inx
  stx PPUCTRL
  stx PPUMASK
  stx $4010
  bit PPUSTATUS
: bit PPUSTATUS
  bpl :-
  ; RAM 비우기
  lda #0
  tax
: sta $00,x
  sta $0200,x
  sta $0300,x
  sta $0400,x
  sta $0500,x
  sta $0600,x
  sta $0700,x
  inx
  bne :-
: bit PPUSTATUS
  bpl :-

  ; --- 매퍼: PRG 16K($8000 자료) + 8K($C000 모듈, 바꿔 가며) + 8K($E000 코어 고정)
  ; 창 뱅크를 먼저 정한 뒤 모드를 바꿔야 함(바꾸는 순간 코드가 사라지지 않게)
  lda #0
  sta PRGE_HI
  lda #3+BASE16*2          ; 8K 뱅크 3 = 16K 뱅크 1 의 뒤쪽(코어). 한국어판은 뒤 판
  sta PRGE_LO
  lda #0
  sta PRGC_HI
  lda #<.bank(wx_overlay)  ; 페이지 모듈
  sta PRGC_LO
  sta cur_c
  lda #%10000010            ; PRG 16K+8K+8K, PRG-RAM 4K+4K
  sta PRG_MODE
  ; $6000-$6FFF = 자원 뱅크 첫 4K(ROM, 글꼴 등), $7000-$7FFF = PRG-RAM 4K(작업 RAM)
  lda #0
  sta $4106
  lda #ASSET_BANK*4
  sta $4116
  lda #$80
  sta $4107
  lda #60
  sta $4117
  jmp reset2               ; 나머지 초기화는 모듈 뱅크(MODP, 지금 $C000)에서 — 코어 공간 절약

forever:
  jsr wait_nmi
  jsr read_pad
  lda mode900
  bne :+
  FAR handle_input
  jsr qk_blink
: jsr idle_tick
  jsr tick_clock
  jsr tick_note
  jsr idle_clock_main
  jsr tk_prep
  FAR snd_tick
  jsr mus_tick
  FAR al_check
  lda sv_due               ; 값 바꾼 뒤 2초 지나면 저장(누를 때마다 ESP 에 쓰지 않음)
  beq :+
  dec sv_due
  bne :+
  FAR rg_save
: lda sg_dlreq             ; 660 에서 고른 새 곡 받기(song.s)
  beq :+
  FAR sg_dl_run
: lda sync_req
  jeq forever
  lda #0
  sta sync_req
  jsr do_sync              ; A = 0 (자동)
  lda mode900
  beq @fv
  lda nchanged             ; 900 에서 날씨 등이 바뀌면 다시 그림
  and #64
  beq @fv
  FAR idle_redraw
@fv:
  jmp forever

; ---------------------------------------------------------------------
; 페이지 읽기 (pidx, sel)
load_page:
  lda #0
  sta ent_on               ; 페이지 번호 입력은 그만
  sta ent_vis
  sta kq_n                 ; 키보드 입력 줄 올리기도 그만
  sta nmi_ready
  sta PPUMASK
  lda #%10000000           ; NMI 는 켜 둠(nmi_ready = 0 이면 컨트롤러만 읽음) — 그리는 동안 누른 버튼도 놓치지 않게
  sta PPUCTRL
  ; (900 테레코 얼굴은 뱅크 7 이라 뱅크 0 비우기는 없앰 12/25)
  lda #0
  sta upd_note
  lda note
  cmp #5                   ; 「更新あり」는 새로 그리면 끝
  bne :+
  lda #$FF
  sta note
: jsr ram_page             ; 받은 판이 있으면 PRG-RAM 에서
  bcc :+
  lda #<$8000
  sta ptr
  lda #>$8000
  sta ptr+1
  jmp :++
: jsr map_rom_cur
  ldx pidx
  lda t_pg_lo,x
  sta ptr
  lda t_pg_hi,x
  sta ptr+1
:
  ; 팔레트
  bit PPUSTATUS
  lda #$3F
  sta PPUADDR
  lda #$00
  sta PPUADDR
  lda #$0F
  sta PPUDATA
  lda #$12
  sta PPUDATA
  lda #$28
  sta PPUDATA
  lda #$30
  sta PPUDATA
  ldy #16
: lda (ptr),y
  sta PPUDATA
  sta palcopy-16,y
  iny
  cpy #28
  bne :-
  ldx #0
: lda spr_pal,x
  sta PPUDATA
  inx
  cpx #16
  bne :-
  lda #3                   ; 스프라이트 CHR = 뱅크 3 (테레코 페이지는 1 로 바꿈)
  sta CHR1_LO
  lda #0
  sta ch_on
  sta mus_pg
  ; 본문 네임테이블(4~25행) = 파일 28번째부터 704바이트
  lda #$20
  sta PPUADDR
  lda #$80
  sta PPUADDR
  clc
  lda ptr
  adc #28
  sta src
  lda ptr+1
  adc #0
  sta src+1
  FAR load_body            ; 본문 네임테이블·속성(롬 판 2 는 압축, src/rle.s)
  ; 링크 표
  ldy #12
  lda (ptr),y
  cmp #16
  bcc :+
  lda #16
: sta nlinks
  lda nlinks
  asl
  asl
  tax
  ldy #0
  cpx #0
  beq @nolinks
: lda (src),y
  sta links,y
  iny
  dex
  bne :-
@nolinks:
  ; src += 링크 수 × 4 → 타일 시작
  ldy #12
  lda (ptr),y
  asl
  asl
  clc
  adc src
  sta src
  lda src+1
  adc #0
  sta src+1
  ; 타일 수 × 16 바이트를 뱅크 4부터
  ldy #8
  lda (ptr),y
  sta cnt
  sta dyn                  ; 글자 쓰기용 타일 자리 = 본문 타일 뒤
  iny
  lda (ptr),y
  sta cnt+1
  sta dyn+1
  ldx #4
  ; cnt *= 16
  .repeat 4
  asl cnt
  rol cnt+1
  .endrepeat
@bank_loop:
  stx CHR0_LO
  lda #0
  sta PPUADDR
  sta PPUADDR
  ; 이번 뱅크에 넣을 양 = min(cnt, 4096)
  lda cnt+1
  cmp #$10
  bcc @last
  txa
  pha
  lda cnt
  pha
  lda cnt+1
  pha
  lda #0
  sta cnt
  lda #$10
  sta cnt+1
  jsr copy_to_ppu
  pla
  sec
  sbc #$10
  sta cnt+1
  pla
  sta cnt
  pla
  tax
  inx
  lda cnt
  ora cnt+1
  bne @bank_loop
  jmp @tiles_done
@last:
  jsr copy_to_ppu
@tiles_done:

  ; --- 머리줄·바닥줄 타일 → 뱅크 2 (ROM 쪽 자료)
  jsr map_rom_cur
  lda #2
  sta CHR0_LO
  lda #0
  sta PPUADDR
  sta PPUADDR
  FAR load_fc              ; 공용 묶음에서 이 페이지 타일만(12/27, src/rle.s)
  jsr map_rom_cur
  ; 머리줄(2~3행) 배치
  ldx pidx
  lda t_fh_lo,x
  sta src
  lda t_fh_hi,x
  sta src+1
  lda t_fhp_lo,x
  sta tmp
  lda t_fhp_hi,x
  sta tmp+1
  lda #$20
  sta PPUADDR
  lda #$40
  sta PPUADDR
  ldy #0
: lda (src),y
  sta PPUDATA
  lda (tmp),y
  lsr                      ; 팔레트 번호 → 위 2비트
  ror
  ror
  and #$C0
  ora #2                   ; 뱅크 2
  sta EXT+64,y
  iny
  cpy #64
  bne :-
  FAR menu_restore         ; B 로 돌아왔으면 직전 페이지 줄에 커서(바닥줄·안내 줄보다 먼저)
  jsr build_footer
  ; 바닥줄 바로 쓰기
  lda #$23
  sta PPUADDR
  lda #$40
  sta PPUADDR
  ldx #0
: lda foot_nt,x
  sta PPUDATA
  lda foot_ext,x
  sta EXT+$340,x
  inx
  cpx #64
  bne :-
  ; 고르기 전·뒤로 바뀌는 줄
  jsr build_alt
  bcc :+
  jsr write_alt
  jsr write_alt_ext
:
  ; 날짜·시각·아이콘 자리 확장 속성 = 뱅크 3, 팔레트 0
  lda #3
  ldx pidx                 ; 757 時報: 시각 칸도 빨강 띠(빨강·노랑·흰 팔레트)
  cpx #JH_IDX
  beq @redt
  cpx #RING_IDX
  bne :+
@redt:
  lda #2
  jsr set_color
  lda tpal
  ora #3
: ldx #18
: sta EXT+64,x
  sta EXT+96,x
  inx
  cpx #30
  bne :-
  jsr build_time
  lda #$20
  sta PPUADDR
  lda #$52
  sta PPUADDR
  ldx #0
: lda time_nt,x
  sta PPUDATA
  inx
  cpx #12
  bne :-
  lda #$20
  sta PPUADDR
  lda #$72
  sta PPUADDR
: lda time_nt,x
  sta PPUDATA
  inx
  cpx #24
  bne :-
  ; 스프라이트 비우기(커서·지도 표시는 아래에서)
  lda #$FF
  ldx #0
: sta oam,x
  inx
  bne :-
  ; 200 天気予報 / 400 災害情報: 받은 값 얹기
  lda pidx
  cmp #WX_IDX
  bne :+
  FAR wx_overlay
: lda pidx
  cmp #QK_IDX
  bne :+
  FAR qk_overlay
: lda pidx
  cmp #QL_IDX
  bne :+
  FAR ql_overlay
: lda pidx                 ; 660 音楽室
  cmp #MUS_IDX
  bne :+
  FAR mus_overlay
: lda pidx                 ; 661 保存した曲
  cmp #SL_IDX
  bne :+
  FAR sl_overlay
: FAR ch_overlay            ; 테레코(750·759·680)
  lda pidx
  cmp #WN_IDX
  bne :+
  FAR wn_overlay
: lda pidx
  cmp #KB_IDX
  bne :+
  FAR kb_overlay
: lda pidx
  cmp #BD_IDX
  bne :+
  FAR bd_overlay
: lda pidx
  cmp #BW_IDX
  bne :+
  FAR bw_overlay
: lda pidx
  cmp #KN_IDX
  beq :+
  cmp #KN2_IDX
  bne :++
: FAR kn_overlay
: lda pidx
  cmp #GB_IDX
  bne :+
  FAR gb_overlay
: lda pidx
  cmp #GE_IDX
  bne :+
  FAR ge_overlay
: lda pidx
  cmp #ALM_IDX
  bne :+
  FAR alm_overlay
: lda pidx
  cmp #RING_IDX
  bne :+
  FAR ring_overlay
: lda pidx
  cmp #OYE_IDX
  bne :+
  FAR oye_overlay
: lda pidx
  cmp #OYA_IDX
  bne :+
  FAR oya_overlay
: lda pidx
  cmp #JH_IDX
  bne :+
  FAR jh_overlay
: lda pidx
  cmp #ST_IDX
  bne :+
  FAR st_overlay
: lda pidx
  cmp #FT_IDX
  bne :+
  FAR ft_overlay
: lda pidx
  cmp #BM_IDX
  bne :+
  FAR bm_overlay
: lda pidx
  cmp #SET_IDX
  bne :+
  FAR rg_on_800
: lda pidx
  cmp #RL_IDX
  beq :+
  cmp #AL_IDX
  bne :++
: FAR dl_overlay
:
.if TRAFFIC
  FAR tr_pages             ; 300·310·311 (traffic.s 가 pidx 를 봄)
.endif
  jsr place_cursor
  ; 다시 켜기
  bit PPUSTATUS
: bit PPUSTATUS
  bpl :-
  lda #0
  sta PPUSCROLL
  sta PPUSCROLL
  lda #%10001000           ; NMI, 스프라이트 $1000
  sta PPUCTRL
  lda #%00011110
  sta PPUMASK
  lda #0
  sta upd
  lda #1
  sta nmi_ready
  rts

; alt 줄 만들기. 없으면 C = 0
build_alt:
  ldx pidx
  lda t_alt_y,x
  bne :+
  clc
  rts
: ; 주소 = $2000 + y*32
  asl
  asl
  asl
  asl
  asl
  sta alt_ppu+1            ; 아래 바이트
  sta alt_ofs
  lda t_alt_y,x
  lsr
  lsr
  lsr
  pha
  ora #$20
  sta alt_ppu
  pla
  ora #>EXT
  sta alt_ofs+1
  lda act
  beq @off
  lda t_aon_lo,x
  sta src
  lda t_aon_hi,x
  sta src+1
  lda t_apon_lo,x
  sta tmp
  lda t_apon_hi,x
  sta tmp+1
  jmp @fill
@off:
  lda t_aoff_lo,x
  sta src
  lda t_aoff_hi,x
  sta src+1
  lda t_apoff_lo,x
  sta tmp
  lda t_apoff_hi,x
  sta tmp+1
@fill:
  ldy #0
: lda (src),y
  sta alt_nt,y
  lda (tmp),y
  lsr
  ror
  ror
  and #$C0
  ora #2
  sta alt_ext,y
  iny
  cpy #64
  bne :-
  sec
  rts

; alt 줄 쓰기(화면 꺼짐 또는 vblank 안에서)
write_alt:
  lda alt_ppu
  sta PPUADDR
  lda alt_ppu+1
  sta PPUADDR
  ldx #0
: lda alt_nt,x
  sta PPUDATA
  inx
  cpx #64
  bne :-
  rts
; alt 줄 확장 속성(PPU 가 아니라 $5000 확장 RAM: vblank 밖에서 써도 됨)
write_alt_ext:
  ldy #0
: lda alt_ext,y
  sta (alt_ofs),y
  iny
  cpy #64
  bne :-
  rts
; 바닥줄 확장 속성
write_foot_ext:
  ldx #0
: lda foot_ext,x
  sta EXT+$340,x
  inx
  cpx #64
  bne :-
  rts

; 게이트 페이지면 act = 0, 아니면 1 (load_page 전에 부름)
reset_act:
  ldx pidx
  lda t_flags,x
  and #2
  eor #2
  lsr
  sta act
  rts

; src → PPUDATA, cnt 바이트
copy_to_ppu:
  ldy #0
  lda cnt+1
  beq @rest
@page:
  lda (src),y
  sta PPUDATA
  iny
  bne @page
  inc src+1
  dec cnt+1
  bne @page
@rest:
  ldx cnt
  beq @done
: lda (src),y
  sta PPUDATA
  iny
  dex
  bne :-
@done:
  ; src 를 끝으로 옮겨 둠(다음 자료 읽기용)
  tya
  clc
  adc src
  sta src
  lda src+1
  adc #0
  sta src+1
  rts

; src → (tmp), X(아래)·Y(위) 바이트, 끝나면 src 는 다음 위치
copy_src_to_tmp:
  stx cnt
  sty cnt+1
  ldy #0
@loop:
  lda cnt
  ora cnt+1
  beq @end
  lda (src),y
  sta (tmp),y
  iny
  bne :+
  inc src+1
  inc tmp+1
: lda cnt
  bne :+
  dec cnt+1
: dec cnt
  jmp @loop
@end:
  tya
  clc
  adc src
  sta src
  lda src+1
  adc #0
  sta src+1
  rts

; 바닥줄 = 표(pidx, sel) → foot_nt/foot_ext
build_footer:
  ldx pidx
  lda act
  bne @on
  ldy t_nfoot,x            ; 고르기 전 = 마지막 바닥줄
  dey
  tya
  jmp @add
@on:
  lda t_flags,x
  and #2
  beq :+
  lda t_nfoot,x            ; 게이트 페이지: 고른 뒤 바닥줄은 마지막 하나를 뺀 수
  sec
  sbc #1
  sta ttmp
  lda sel
  cmp ttmp
  bcc @add
  lda #0
  jmp @add
: lda sel
  cmp t_nfoot,x
  bcc @add
  lda #0
@add:
  clc
  adc t_foot_first,x
  tax
  lda t_ff_lo,x
  sta src
  lda t_ff_hi,x
  sta src+1
  lda t_ffp_lo,x
  sta tmp
  lda t_ffp_hi,x
  sta tmp+1
  ldy #0
: lda (src),y
  sta foot_nt,y
  lda (tmp),y
  lsr
  ror
  ror
  and #$C0
  ora #2
  sta foot_ext,y
  iny
  cpy #64
  bne :-
  rts

; 날짜 "MM/DD" 18~22열(노랑), 시각 "HH:MM" 24~28열(흰), 29열 아이콘
put_digit2:                ; A = 0~99, X = time_nt 위치, Y = 글자 바탕(0 노랑 / 26 흰)
  sty ttmp
  pha
  lda clock_ok             ; 시각을 아직 못 맞췄으면 숫자 대신 빈칸
  bne :+
  pla
  lda #12
  jsr put_char
  lda #12
  jmp put_char
: pla
  ldy #0
: cmp #10
  bcc :+
  sbc #10
  iny
  bne :-
: pha
  tya
  jsr put_char
  pla
put_char:                  ; A = 글자 0~12
  asl
  clc
  adc ttmp                 ; UI 타일 = 뱅크 3 안 번호
  sta time_nt,x
  clc
  adc #1
  sta time_nt+12,x
  inx
  rts

build_time:
  ldx #0
  ldy #0
  lda day_m
  jsr put_digit2
  lda #10                  ; '/'
  jsr put_char
  ldy #0
  lda day_d
  jsr put_digit2
  lda #12                  ; ' '
  jsr put_char
  ldy #26
  lda hour
  jsr put_digit2
  lda #11                  ; ':'
  jsr put_char
  ldy #26
  lda min
  jsr put_digit2
  ; 아이콘
  lda sig
  asl
  clc
  adc #UI_ICON
  sta time_nt,x
  clc
  adc #1
  sta time_nt+12,x
  rts

place_cursor:              ; 커서(OAM 0번) + 값 줄 ◀▶(OAM 62·63). 다른 스프라이트는 그대로
  jsr place_cursor0
  FAR val_marks
  rts
place_cursor0:
  lda pidx                 ; 703·704 키보드
  cmp #KN_IDX
  beq :+
  cmp #KN2_IDX
  bne :++
: FAR kn_cursor
  rts
:
  lda pidx                 ; 811 키보드는 따로
  cmp #KB_IDX
  bne :+
  FAR kb_cursor
  rts
: lda #$FF
  sta oam
  lda nlinks
  beq @no
  lda act
  beq @no
  lda sel
  asl
  asl
  tax
  lda links+1,x            ; y 타일
  asl
  asl
  asl
  clc
  adc #3                   ; 목업: y*8+4, OAM은 한 줄 위
  sta oam
  lda #$FF                 ; 타일 1023 = 뱅크 3의 255
  sta oam+1
  lda ch_on                ; 테레코가 있으면 커서는 팔레트 2
  beq :+
  lda #2
: sta oam+2
  lda links,x
  asl
  asl
  asl
  sta oam+3
@no:
  rts

; ---------------------------------------------------------------------
; 컨트롤러는 NMI 가 매 프레임 읽고 새로 눌린 버튼을 pad_latch 에 모아 둠
; (받기 처리 등으로 main 이 몇 프레임 바빠도 누른 것을 놓치지 않게)
read_pad:
  lda pad
  sta padold
  lda nmi_prev
  sta pad
  lda pad_latch2           ; 2P 는 한꺼번에
  ldx #0
  stx pad_latch2
  sta padnew2
  lda pad_latch            ; 1P 는 한 번에 버튼 하나씩(A 먼저). 같은 프레임에 눌린 나머지는 다음 프레임에
  bne @one
  ldx pq_r                 ; 고리에서 하나
  cpx pq_w
  beq @z
  lda pq_buf,x
  sta pad_latch
  inx
  txa
  and #7
  sta pq_r
  lda pad_latch
@one:
  ldx #$80
: txa
  and pad_latch
  bne :+
  txa
  lsr
  tax
  bne :-
: sta padnew
  eor pad_latch
  sta pad_latch
  rts
@z:
  sta padnew
  rts

.segment "MODX"            ; 코어 공간이 모자라 버튼 처리 전체를 모듈로(FAR handle_input)
handle_input:
  lda pidx                 ; 703·704 伝言板 키보드
  cmp #KN_IDX
  beq :+
  cmp #KN2_IDX
  bne :++
: FAR bd_input
  rts
: lda pidx                 ; 페이지 번호 입력(1P START·2P 십자)·2P 버튼 — 키보드·알람 화면 밖에서
  cmp #KB_IDX
  beq @kb
  cmp #RING_IDX
  beq :+
  cmp #OYA_IDX
  beq :+
  cmp #JH_IDX
  beq :+
  jsr ent_input
  bcc :+
  rts
: lda pidx
  cmp #KB_IDX
  bne :+
@kb:
  FAR kb_input
  rts
: lda pidx                 ; 701·702 伝言板
  cmp #BW_IDX
  beq :+
  cmp #BA_IDX
  bne :++
: FAR bd_input
  rts
: lda pidx                 ; 810 Wi-Fi 목록: ↑↓ 는 쪽 단위
  cmp #WN_IDX
  bne :+
  lda padnew
  and #(BTN_UP|BTN_DOWN)
  beq :+
  FAR wn_ud
  rts
: lda pidx                 ; 510 ごみ 설정
  cmp #GE_IDX
  bne :+
  FAR ge_input
  rts
: lda pidx                 ; 알람이 울리는 중
  cmp #RING_IDX
  bne :+
  jmp ring_input
: lda pidx                 ; おやすみ 화면
  cmp #OYA_IDX
  bne :+
  FAR oy_input
  rts
: lda pidx                 ; 時報 화면: 아무 버튼이나 → 900
  cmp #JH_IDX
  bne :+
  FAR jh_input
  rts
: lda pidx                 ; 821·823 지역 고르기는 따로
  cmp #RL_IDX
  beq :+
  cmp #AL_IDX
  bne :++
: FAR dl_input
  rts
:
  lda pidx                 ; 661 保存した曲은 따로
  cmp #SL_IDX
  bne :+
  FAR sl_input
  rts
:
.if TRAFFIC
  FAR tr_input             ; 311 은 여기서 끝(C = 1), 310 의 A 는 회사만 기억하고 보통 링크로
  bcc :+
  rts
:
.endif
  ldx pidx
  lda t_flags,x
  and #2
  beq @active
  lda act
  bne @active
  ; --- 게이트 페이지, 고르기 전: A = 고르기 시작, B = 위로, ←→ = 주제 이동
  lda padnew
  and #BTN_A
  beq @nolinks
  lda nlinks
  beq @nolinks
  lda #1
  sta act
  lda sel                  ; 지난번 줄(처음이면 0)
  cmp nlinks
  bcc :+
  lda #0
  sta sel
: lda pidx                 ; 750 은 말풍선이 바뀌므로 다시 그림
  cmp #ALM_IDX
  bne :+
  jmp load_page
: jmp cursor_moved
@nolinks:
  jmp @back_lr

@active:
  ; --- ↑↓
  lda padnew
  and #(BTN_UP|BTN_DOWN)
  beq @lr
  lda nlinks
  beq @lr
  ldx pidx
  lda t_flags,x
  and #1
  bne @grid_ud
  ; 목록: 돌아가며
  lda padnew
  and #BTN_UP
  beq :+
  lda sel
  bne @dec
  lda nlinks
@dec:
  sec
  sbc #1
  sta sel
  jmp cursor_moved
: lda sel
  clc
  adc #1
  cmp nlinks
  bcc :+
  lda #0
: sta sel
  jmp cursor_moved
@grid_ud:
  ; 줄 수 = (n+1)/2, r = sel/2, c = sel&1
  lda nlinks
  clc
  adc #1
  lsr
  sta tmp                  ; 줄 수
  lda sel
  lsr
  sta tmp+1                ; r
  lda padnew
  and #BTN_UP
  beq :+
  lda tmp+1
  bne @r_dec
  lda tmp
@r_dec:
  sec
  sbc #1
  jmp @r_set
: lda tmp+1
  clc
  adc #1
  cmp tmp
  bcc @r_set
  lda #0
@r_set:
  asl
  sta tmp+1
  lda sel
  and #1
  ora tmp+1
  jmp @clamp_sel
@lr:
  lda padnew
  and #(BTN_LEFT|BTN_RIGHT)
  jeq @ab
  lda pidx                 ; 750 알람 설정
  cmp #ALM_IDX
  bne :+
  FAR alm_lr
  rts
: lda pidx                 ; 751 おやすみ通知
  cmp #OYE_IDX
  bne :+
  FAR oy_lr
  rts
: lda pidx                 ; 840 2P 북마크
  cmp #BM_IDX
  bne :+
  jmp bm_step
: lda pidx                 ; 800 「待受までの時間」: ←→ 로 바꾸기
  cmp #SET_IDX
  bne @lr2
  lda sel
  bne :+
  FAR lang_toggle          ; 800 「言語」: 다른 언어 판으로(lang.s)
  rts
: cmp #5
  bne @lr2
@idle_step:                ; ← 는 줄이고, → 와 A 는 늘림
  lda padnew
  and #BTN_LEFT
  bne :+
  ldx idle_i
  inx
  cpx #7
  bcc :++
  ldx #0
  beq :++
: ldx idle_i
  dex
  bpl :+
  ldx #6
: stx idle_i
  jsr idle_set
  lda #120                 ; 2초 뒤 저장, 값 칸만 다시
  sta sv_due
  ldx #0
  FAR vc_begin
  FAR rg_idle_val
  FAR vc_end
  rts
@lr2:
  ldx pidx
  lda t_flags,x
  and #1
  beq :+
  lda nlinks               ; 격자: 왼쪽·오른쪽 칸 바꾸기
  beq @ab
  lda sel
  eor #1
@clamp_sel:
  cmp nlinks
  bcc :++
  ldx nlinks
  dex
  txa
  jmp :++
: lda t_flags,x            ; 게이트 목록은 ←→ 아무것도 안 함
  and #2
  bne @ab
  jmp @nav
: sta sel
  jmp cursor_moved

@ab:
  lda padnew
  and #BTN_A
  jeq @b
  lda nlinks
  jeq @b
  lda pidx                 ; 840 2P 북마크: A 로도 다음 값
  cmp #BM_IDX
  bne :+
  jmp bm_step
: lda pidx                 ; 800 「待受までの時間」은 A 로도 다음 값
  cmp #SET_IDX
  bne :++
  lda sel
  bne :+
  FAR lang_toggle          ; 800 「言語」 A: 다른 언어 판으로
  rts
: cmp #5
  jeq @idle_step
: lda pidx                 ; 660 音楽室: 내장곡·오늘 곡 재생 / 정지, 「保存した曲」 은 보통 링크
  cmp #MUS_IDX
  bne :+
  FAR sg_660a
  bcc :+
  rts
: lda sel
  asl
  asl
  tax
  lda pidx                 ; 810: 네트워크 / 再検索
  cmp #WN_IDX
  bne :+
  FAR wn_on_a
  bcc :+
  rts
: lda pidx                 ; 700 伝言板: 고른 글
  cmp #BD_IDX
  bne :+
  FAR bd_on_a
: lda pidx                 ; 750: テスト 는 울리기, 아ラーム·時報·音 은 A 로도 다음 값
  cmp #ALM_IDX
  bne :+
  lda sel
  cmp #4
  bne @alm_v
  lda #1                   ; 테스트: 「5分後」 없음
  sta al_test
  jmp al_fire
@alm_v:
  cmp #1
  beq :+
  cmp #5                   ; おやすみ → 751 (아래 링크로)
  beq :+
  FAR alm_lr
  rts
: lda pidx                 ; 751 おやすみ通知: テスト 는 띄우기, ON/OFF 는 A 로도
  cmp #OYE_IDX
  bne :+
  FAR oy_a
  rts
: lda pidx                 ; 650 운세 메뉴: 고른 별자리로 값 만들기
  cmp #FM_IDX
  bne :+
  txa
  pha
  FAR fortune_roll
  pla
  tax
: lda links+2,x            ; 이동할 페이지 번호(16비트) → 표에서 찾기
  sta tmp
  lda links+3,x
  sta tmp+1
  ldx #0
: lda t_no_lo,x
  cmp tmp
  bne :+
  lda t_no_hi,x
  cmp tmp+1
  beq @fwd
: inx
  cpx #NPAGES
  bne :--
  lda tmp+1                ; 900 待受画面
  cmp #>900
  bne :+
  lda tmp
  cmp #<900
  bne :+
  jmp enter_900
: jmp @n4                  ; ROM에 없는 페이지(아직)
@b:
  lda padnew
  and #BTN_B
  jeq @n4
  ldx pidx
  lda t_flags,x
  and #2
  beq @back_lr             ; 게이트 아님 → 위로
  lda #0                   ; 게이트: 고르기 그만
  sta act
  lda pidx
  cmp #ALM_IDX
  bne :+
  jmp load_page
: jmp cursor_moved

@back_lr:
  lda padnew
  and #BTN_B
  beq @nav
  ldx pidx
  cpx #FT_IDX              ; 651 → 650: 고른 별자리에 커서를 남김
  bne :+
  inc ft_back
: lda t_parent,x
  cmp #$FF
  beq @n4
  tax
  lda pidx
  sta menu_from
  jmp @go
@nav:
  lda padnew
  and #BTN_LEFT
  beq :+
  ldx pidx
  lda t_prev,x
  jmp @nav2
: lda padnew
  and #BTN_RIGHT
  beq @n4
  ldx pidx
  lda t_next,x
@nav2:
  cmp #$FF
  beq @n4
  tax
@fwd:
  FAR ret_push             ; 돌아올 때 이 줄에 커서
@go:
  stx pidx
  lda #0
  sta sel
  jsr reset_act
  FAR dl_on_go
  FAR ft_on_go
  FAR wn_on_go
  jsr load_page
  rts
@n4:
@n6:
  rts

.segment "CODE"
; 伝言 키보드 입력 줄: kchr 의 열 kq_d0 부터 2열(타일 4개)을 CHR 에 올림. NMI(화면 켜짐)·kin_flush(꺼짐)
kq_cols:
  lda #2                   ; 한 프레임 2열(타일 4개). 3열은 vblank 를 넘음
  sta kq_lim
@l:
  lda kq_n
  beq @x
  lda kq_d0                ; 타일 = kq_base + 2*열
  asl
  clc
  adc kq_base
  sta kq_t
  lda kq_base+1
  adc #0
  sta kq_t+1
  lda kq_d0                ; 원본 = kchr + 32*열
  lsr
  lsr
  lsr
  sta cw+1
  lda kq_d0
  asl
  asl
  asl
  asl
  asl
  clc
  adc kq_src               ; 원본: 伝言 입력 줄(kchr) 또는 값 칸(vcbuf)
  sta cw
  lda cw+1
  adc kq_src+1
  sta cw+1
  jsr kq_tile
  inc kq_t
  bne :+
  inc kq_t+1
: lda cw
  clc
  adc #16
  sta cw
  bcc :+
  inc cw+1
: jsr kq_tile
  inc kq_d0
  dec kq_n
  dec kq_lim
  bne @l
@x:
  rts
kq_tile:
  lda kq_t+1
  clc
  adc #4
  sta CHR0_LO
  lda kq_t
  lsr
  lsr
  lsr
  lsr
  sta PPUADDR
  lda kq_t
  asl
  asl
  asl
  asl
  sta PPUADDR
  ldy #0
: lda (cw),y
  sta PPUDATA
  iny
  cpy #16
  bne :-
  rts

cursor_moved:
  jsr place_cursor
  jsr build_footer
  jsr write_foot_ext         ; 확장 속성은 지금(main), 이름표는 NMI 에서
  lda upd
  ora #4
  sta upd
  jsr build_alt
  bcc :+
  jsr write_alt_ext
  lda upd
  ora #8
  sta upd
: rts

; 머리줄 알림 A(0~4) 띄우기 / $FF = 원래 머리줄
show_note:
  sta note
  cmp #$FF
  beq @restore
  ; UI_NOTE + A*26
  sta tmp
  asl
  asl
  asl
  sta tmp+1                ; ×8
  lda tmp
  asl
  asl
  asl
  asl
  clc
  adc tmp+1                ; ×24
  adc tmp
  adc tmp                  ; ×26
  adc #UI_NOTE
  ldx #0
: sta head_nt,x
  pha
  lda #3                   ; 뱅크 3, 팔레트 0
  sta head_ext,x
  pla
  clc
  adc #1
  inx
  cpx #26
  bne :-
  jmp @set
@restore:
  ldx pidx
  lda t_fh_lo,x
  sta src
  lda t_fh_hi,x
  sta src+1
  lda t_fhp_lo,x
  sta tmp
  lda t_fhp_hi,x
  sta tmp+1
  ldx #0
  ldy #5
@r1:
  lda (src),y
  sta head_nt,x
  lda (tmp),y
  lsr
  ror
  ror
  and #$C0
  ora #2
  sta head_ext,x
  inx
  iny
  cpx #13
  bne @r2
  ldy #37                  ; 아랫줄 5열 = 32 + 5
@r2:
  cpx #26
  bne @r1
@set:
  jsr build_time
  lda upd
  ora #3                   ; 알림 + 아이콘(시각 줄)
  sta upd
  rts

tick_note:
  lda note_t
  beq @done
  dec note_t
  bne @done
  lda note_next
  cmp #1
  bne :+
  lda #0                   ; 받기 끝 → 전파 정상, 「受信完了」 2초
  sta sig
  lda #1
  jsr show_note
  lda #120
  sta note_t
  lda #$FF
  sta note_next
  rts
: lda #$FF                ; 알림만 지움(전파 아이콘은 받기 결과대로 둠)
  jsr show_note
@done:
  rts

tick_clock:
  inc frames
  lda frames
  cmp #60
  jcc @done
  lda #0
  sta frames
  inc secs
  jsr idle_second
  ; 다시 시도 초읽기
  lda retry_s
  ora retry_s+1
  beq :++
  lda retry_s
  bne :+
  dec retry_s+1
: dec retry_s
  lda retry_s
  ora retry_s+1
  bne :+
  inc sync_req
: lda secs
  cmp #60
  bcc @done
  lda #0
  sta secs
  inc min
  lda mode900
  beq :+
  lda min
  cmp #60
  bcs :+
  jsr idle_minute          ; (화면을 다시 그릴 수 있음)
: lda min
  ; 10분마다 받기(manifest + 날씨). 1의 자리가 0인지
  ldx #0
: cmp #10
  bcc :+
  sbc #10
  inx
  bne :-
: cmp #0
  bne :+
  inc sync_req
: lda min
  cmp #60
  bcc @show
  inc sync_req
  lda #0
  sta min
  inc hour
  lda hour
  cmp #24
  bcc @show
  lda #0
  sta hour
  FAR day_next             ; 자정: 날짜도 넘김(받기가 늦거나 끊겨도 날짜가 맞게, 12/26 점검)
@show:
  jsr build_time
  lda upd
  ora #1
  sta upd
  FAR al_minute            ; 알람·おやすみ·시보
@done:
  rts

far_call:
  lda cur_c
  pha
  lda far_bk
  sta cur_c
  sta PRGC_LO
  lda far_a
  jsr far_jmp
  php
  sta far_a
  pla
  sta far_p
  pla
  sta cur_c
  sta PRGC_LO
  lda far_p
  pha
  lda far_a
  plp
  rts
far_jmp:
  jmp (far_vec)

wait_nmi:
  lda nmi_count
: tax                      ; 기다리는 동안 2P 마이크($4016 bit 2)를 모음(mic.s)
  lda JOY1
  ora mic_acc
  sta mic_acc
  txa
  cmp nmi_count
  beq :-
  rts

; ---------------------------------------------------------------------
nmi:
  pha
  txa
  pha
  tya
  pha
  inc nmi_count
  lda nmi_ready
  bne :+
  jmp @out
:
  lda mode900
  beq :+
  jsr nmi_900              ; 900 은 스프라이트 없음(OAM DMA 생략, vblank 시간)
  lda #0
  jmp @upd_done
: lda #0
  sta OAMADDR
  lda #>oam
  sta OAMDMA
  lda kq_n                 ; 伝言 키보드 입력 줄·값 칸(3열씩). 이 프레임은 다른 것을 쓰지 않음
  beq :+
  jsr kq_cols
  jmp @upd_done
: lda nq_n                 ; 네임테이블 줄(750 큰 시각): 한 프레임 2줄
  beq :+
  jsr nq_rows
  jmp @upd_done
: lda ent_vis              ; 페이지 번호 입력 중: 머리줄 1~3열
  beq :+++
  lda #$20
  sta PPUADDR
  lda #$40
  sta PPUADDR
  ldx #0
: lda ent_nt,x
  sta PPUDATA
  inx
  cpx #5
  bne :-
  lda #$20
  sta PPUADDR
  lda #$60
  sta PPUADDR
: lda ent_nt,x
  sta PPUDATA
  inx
  cpx #10
  bne :-
:
  ; 받는 중: 머리줄 오른쪽 끝 아이콘의 노랑 막대가 8프레임마다 하나씩 차오름(받는 동안 main 이 바빠도 NMI 는 돈다)
  lda sig
  cmp #2
  bne @no_rx
  lda nmi_count
  and #7
  bne @no_rx
  inc rx_fr
  lda rx_fr
  and #3
  asl
  clc
  adc #UI_RX
  tax
  lda #$20
  sta PPUADDR
  lda #$5D
  sta PPUADDR
  stx PPUDATA
  inx
  lda #$20
  sta PPUADDR
  lda #$7D
  sta PPUADDR
  stx PPUDATA
@no_rx:
  lda upd                  ; 바닥줄(64칸)이 있으면 그 프레임은 바닥줄만(vblank 넘침 → 화면이 한두 프레임 튐)
  and #4
  beq :+
  jmp @foot
: lda upd
  and #1
  beq @no_time
  lda #$20
  sta PPUADDR
  lda #$52
  sta PPUADDR
  ldx #0
: lda time_nt,x
  sta PPUDATA
  inx
  cpx #12
  bne :-
  lda #$20
  sta PPUADDR
  lda #$72
  sta PPUADDR
: lda time_nt,x
  sta PPUDATA
  inx
  cpx #24
  bne :-
@no_time:
  lda upd
  and #2
  beq @no_head
  lda #$20
  sta PPUADDR
  lda #$45
  sta PPUADDR
  ldx #0
: lda head_nt,x
  sta PPUDATA
  lda head_ext,x
  sta EXT+64+5,x
  inx
  cpx #13
  bne :-
  lda #$20
  sta PPUADDR
  lda #$65
  sta PPUADDR
: lda head_nt,x
  sta PPUDATA
  lda head_ext,x
  sta EXT+96+5-13,x
  inx
  cpx #26
  bne :-
@no_head:
  jmp @no_foot
@foot:
  lda #$23
  sta PPUADDR
  lda #$40
  sta PPUADDR
  ldx #0
: lda foot_nt,x
  sta PPUDATA
  inx
  cpx #64
  bne :-
  lda upd                  ; 시각·머리줄·alt 는 다음 프레임에
  and #$FB
  sta upd
  jmp @upd_done
@no_foot:
  lda upd                  ; alt 줄은 시각·머리줄이 없는 프레임에만
  and #3
  bne :+
  lda upd
  and #8
  beq :+
  jsr write_alt
  lda #0
  sta upd
  jmp @upd_done
: lda upd
  and #8                   ; alt 만 남김
  sta upd
@upd_done:
  lda orb_x                ; 900 작은 이동(그 밖에서는 0)
  sta PPUSCROLL
  lda orb_y
  sta PPUSCROLL
  lda #%10001000
  sta PPUCTRL
@out:
  lda #1                   ; 컨트롤러
  sta JOY1
  lda #0
  sta JOY1
  ldx #8
: lda JOY1
  lsr
  rol nmi_pad
  dex
  bne :-
  lda nmi_pad
  ora TEST_PAD             ; 시험용: 에뮬레이터 스크립트가 $07F0에 버튼을 써 넣음(실기에서는 늘 0)
  sta nmi_pad
  lda nmi_prev             ; 새로 눌린 것 → 8칸 고리(같은 버튼을 두 번 눌러도 합쳐지지 않게)
  eor #$FF
  and nmi_pad
  beq :+
  ldx pq_w
  sta pq_buf,x
  inx
  txa
  and #7
  sta pq_w
: lda nmi_pad
  sta nmi_prev
  ldx #8                   ; 2P (FC: 십자·A·B, START·SELECT 없음)
: lda JOY2
  lsr
  rol nmi_pad2
  dex
  bne :-
  lda nmi_pad2
  ora TEST_PAD+1           ; 시험용 2P ($07F1)
  sta nmi_pad2
  lda nmi_prev2
  eor #$FF
  and nmi_pad2
  ora pad_latch2
  sta pad_latch2
  lda nmi_pad2
  sta nmi_prev2
  lda mus_on               ; 음악 엔진(화면 일은 위에서 끝남). 뱅크는 cur_c 로 되돌림
  beq @nmus
  lda mus_lock
  ora mus_nb
  bne @nmus
  inc mus_nb
  cli                      ; 900 전광판 IRQ 는 엔진 도중에도 제때
  lda #<.bank(mus_nmi_upd)
  sta PRGC_LO
  jsr mus_nmi_upd
  lda cur_c
  sta PRGC_LO
  sei
  dec mus_nb
@nmus:
  pla
  tay
  pla
  tax
  pla
  rti

irq:
  pha
  lda mode900
  beq :+
  pla
  jmp irq_900
: sta IRQ_DIS              ; 900 밖에서는 IRQ 를 쓰지 않음
  pla
  rti

.segment "MODP"
; B 로 돌아온 페이지: 직전 페이지(menu_from)를 가리키는 링크가 하나뿐이면 그 줄에 커서, 게이트 페이지면 고르는 중으로
;  (같은 곳으로 가는 링크가 여럿이면 — 650 별자리, 821 지역 등 — 그 페이지 자체 처리에 맡김)
menu_restore:
  ldx menu_from
  cpx #$FF
  beq @no
  lda #$FF
  sta menu_from
  lda t_no_lo,x
  sta tmp
  lda t_no_hi,x
  sta tmp+1
  lda #$FF
  sta tmp2                 ; 찾은 줄
  ldx #0
  ldy #0
@lp:
  cpy nlinks
  beq @end
  lda links+2,x
  cmp tmp
  bne @nx
  lda links+3,x
  cmp tmp+1
  bne @nx
  lda tmp2
  cmp #$FF
  bne @no                  ; 둘째 — 맡김
  sty tmp2
@nx:
  inx
  inx
  inx
  inx
  iny
  bne @lp
@end:
  lda tmp2
  cmp #$FF
  beq @no
  sta sel
  ldx pidx
  lda t_flags,x
  and #2
  beq :+
  lda #1
  sta act
: sec
  bcs :+
@no:
  clc
: FAR ret_restore          ; A 로 들어갔던 페이지면 그때 커서로
  rts


.segment "MODP"

.segment "MODP"
reset2:
  lda #0
  tax
: sta $7000,x
  sta $7100,x
  sta $7200,x
  sta $7300,x
  sta $7400,x
  sta $7500,x
  sta $7600,x
  sta $7700,x
  sta $7800,x
  sta $7900,x
  sta $7A00,x
  sta $7B00,x
  sta $7C00,x
  sta $7D00,x
  sta $7E00,x
  sta $7F00,x
  inx
  bne :-
  lda #0
  sta PRG8_HI
  lda #BASE16
  sta PRG8_LO
  ; CHR: CHR-RAM, 4K 모드
  lda #%01000001
  sta CHR_CTRL
  lda #0
  sta CHR0_HI
  sta CHR1_HI
  sta CHR0_LO
  lda #3
  sta CHR1_LO              ; 스프라이트 = 뱅크 3
  ; $2000 네임테이블: CIRAM, 확장 속성 = FPGA-RAM 첫 1K, 팔레트 + 타일 뱅크 확장
  lda #0
  sta NT0_BANK
  sta FPGA_BANK
  lda #%00000011
  sta NT0_CTRL
  ; $2800·$2C00 (세로로 넘친 줄)은 $2000·$2400 와 같게 — 900 작은 이동으로 위로 올라갈 때 맨 아래에 비침(12/25)
  sta NT0_CTRL+2           ; NT2_CTRL = NT0 과 같음
  lda #0
  sta NT0_BANK+2           ; NT2_BANK
  lda #1
  sta NT0_BANK+3           ; NT3_BANK = 900 의 $2400 과 같음(CIRAM 2쪽)
  lda #%00000111
  sta NT0_CTRL+3           ; NT3_CTRL

  ; --- CHR-RAM 전부 0 (4K 뱅크 8개)
  lda #0
  sta tmp
@clr_bank:
  lda tmp
  sta CHR0_LO
  lda #0
  sta PPUADDR
  sta PPUADDR
  ldy #16
  ldx #0
@clr_b:
  sta PPUDATA
  inx
  bne @clr_b
  dey
  bne @clr_b
  inc tmp
  lda tmp
  cmp #8
  bne @clr_bank

  ; --- 네임테이블 $2000 과 확장 속성 비우기
  lda #$20
  sta PPUADDR
  lda #0
  sta PPUADDR
  ldx #0
  ldy #4
: sta PPUDATA
  sta EXT,x
  sta EXT+$100,x
  sta EXT+$200,x
  sta EXT+$300,x
  inx
  bne :-
  dey
  bne :-

  ; --- UI 타일 → 뱅크 3, 커서 → 뱅크 3 마지막 타일
  lda #3
  sta CHR0_LO
  lda #0
  sta PPUADDR
  sta PPUADDR
  lda #ASSET_BANK           ; UI 타일은 자원 뱅크 $9000~
  sta PRG8_LO
  lda #<ui_chr
  sta src
  lda #>ui_chr
  sta src+1
  lda #<(ui_ntiles*16)
  sta cnt
  lda #>(ui_ntiles*16)
  sta cnt+1
  jsr copy_to_ppu
  lda #$0F
  sta PPUADDR
  lda #$D0
  sta PPUADDR
  ldx #0
: lda spr_tiles,x          ; $FD 고리, $FE 점, $FF 커서
  sta PPUDATA
  inx
  cpx #48
  bne :-
  ; $F0~$F7 = 500 오늘 칸 테두리(스프라이트, 색 2 흰)
  lda #$0F
  sta PPUADDR
  lda #$00
  sta PPUADDR
  ldx #0
: lda #0
  ldy #8
: sta PPUDATA              ; 면 0 = 비움
  dey
  bne :-
  ldy #8
: lda box_tiles,x
  sta PPUDATA              ; 면 1 = 선
  inx
  dey
  bne :-
  cpx #64
  bne :---

  ; --- 시각(SNTP 전 임시): 12/23 18:40
  lda #12
  sta day_m
  lda #23
  sta day_d
  lda #18
  sta hour
  lda #40
  sta min
  lda #$FF
  sta note
  lda #0
  sta sig

  FAR mus_init              ; 소리 엔진 (APU·Rainbow 확장음 초기화)
  FAR sg_init               ; 받은 곡 목록(다음 받기에서 읽음)
.ifdef MUS_TEST
  lda #0
  jsr mus_play
.endif

  lda #$FF
  sta menu_from
  lda #IDX_MENU
  sta pidx
  lda #0
  sta sel
  jsr reset_act
  jsr load_page
  ; 통신: ESP 준비 → 지난번 받은 페이지 읽기 → 받기
  FAR rg_defaults
  lda #1                   ; 받는 동안 콜론이 번갈아 깜빡임
  sta ld_blink
  jsr enter_900            ; 켜면 대기화면부터(목업과 같음). 시각은 「--:--」
  FAR net_init
  FAR idle_redraw          ; 저장해 둔 날씨 등으로
  lda #0
  jsr do_sync
  lda #0
  sta ld_blink
  lda #1                   ; 콜론을 보통(초마다)으로
  sta clk_dirty
  lda mode900              ; 받은 날씨 등으로 다시 그림
  beq :+
  FAR idle_redraw
: jmp forever

.segment "RODATA"           ; (12/25: MODP 자리가 모자라 코어로. 510 묻기 창도 씀)
; 500 테두리 타일: TL T TR L R BL B BR (각 8줄, 선은 1열/6열·1줄/6줄)
box_tiles:
  .byte $00,$7F,$40,$40,$40,$40,$40,$40
  .byte $00,$FF,$00,$00,$00,$00,$00,$00
  .byte $00,$FE,$02,$02,$02,$02,$02,$02
  .byte $40,$40,$40,$40,$40,$40,$40,$40
  .byte $02,$02,$02,$02,$02,$02,$02,$02
  .byte $40,$40,$40,$40,$40,$40,$7F,$00
  .byte $00,$00,$00,$00,$00,$00,$FF,$00
  .byte $02,$02,$02,$02,$02,$02,$FE,$00

.segment "VECTORS"
  .word nmi, reset, irq
