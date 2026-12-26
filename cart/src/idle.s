; =====================================================================
;  900 待受画面  (main.s 에서 .include)
;   - 아무 버튼도 IDLE_S 초 동안 안 누르면(또는 START) 들어감. 아무 버튼이나 누르면 100 메뉴로
;   - 지역 이름, 큰 시계(콜론 깜빡임), 날짜, 날씨 3칸(いま·きょう·あす), 아래 전광판
;   - 번인 방지: 10분마다 배치 4가지를 돌아가며
;   - 전광판: 26~27행, 스캔라인 IRQ 로 이 두 줄만 가로 스크롤(네임테이블 $2000+$2400 64열 고리)
;     조각(.st)은 받기 때마다 PRG-RAM 뱅크 13/14 에 번갈아 받아 둠
;  CHR 뱅크 1: 0~127 전광판 고리, 128~ 큰 시계, 176~ 날씨 아이콘, 196 칸 나눔 줄
; =====================================================================

IDLE_S   = 120             ; 2분(목업 800 「待受までの時間」 기본값과 같게)
TK_ROW   = 26
T_BIG    = 128
T_WICON  = 176
T_SEP    = 196
IRQ_LINE = 206
IRQ_LATCH = $4150
IRQ_EN    = $4151
IRQ_DIS   = $4152
NT1_BANK  = $4127
NT1_CTRL  = $412B
TK_RAM0   = 13             ; 조각 저장 PRG-RAM 뱅크 13 의 앞 8K / 뒤 8K 번갈아
ST_FID0   = 16
NSTRIP_MAX = 5+TRAFFIC*6   ; 고정 5 + 交通 6(고른 노선, traffic.s trs_prep)

.segment "ZEROPAGE"
mode900:  .res 1
tk_x:     .res 2           ; 전광판 스크롤(0~511)
tk_next:  .res 1           ; 다음에 쓸 고리 열(0~63)
tk_ready: .res 1           ; tkbuf 준비됨
irq_ctrl: .res 1
irq_x:    .res 1
clk_dirty:.res 1
cw:       .res 2           ; NMI 전용(main 의 tmp 를 건드리지 않게)

.segment "BSS"
idle_s:   .res 2
idle_lim: .res 2
idle_i:   .res 1
lay:      .res 1
lay_min:  .res 1           ; 배치 바꾼 뒤 지난 분
tk_on:    .res 1           ; 조각이 하나라도 있음
tk_bank:  .res 1           ; 지금 쓰는 조각 뱅크
tk_seg:   .res 1
tk_c:     .res 1           ; 조각 안 열(cols 이상이면 사이 띄우기)
tk_pal:   .res 1
st_n:     .res 1
st_lo:    .res NSTRIP_MAX
st_hi:    .res NSTRIP_MAX
st_cols:  .res NSTRIP_MAX
st_colr:  .res NSTRIP_MAX
prg_lo:   .res 1           ; $8000 뱅크 그림자(NMI·전광판 준비에서 되돌리기용)
prg_hi:   .res 1
clk_addr: .res 2
ld_blink: .res 1           ; 1 = 켤 때 받는 중: 콜론 두 점이 번갈아(NMI)
clk_dot:  .res 1           ; 콜론 점 타일
idle_drawn_day: .res 1
st_first: .res 1
st_hv:    .res 1           ; 이번에 받은 조각 파일(비트 0~4)
st_have:  .res 1           ; 지금 전광판에 있는 조각 파일 — 2 = 정지 공지, 4 = 기념일
hl_a:     .res 1
hl_b:     .res 1
st_bank:  .res 1
st_half:  .res 1
st_lim:   .res 1
tk_half:  .res 1

.segment "WRAM"
st_sb:    .res NSTRIP_MAX  ; 조각마다 st_bit(읽음 숨기기용)
rd_flags: .res 1           ; 읽음: 8 = 放送局だより(680~683 을 열었음), 4 = 今日の絵(683)
rd_crc:   .res 8           ; 기념일·새 호 조각의 CRC(바뀌면 다시 안 읽음으로)
clkbuf:   .res 85          ; 5줄 × 17
clkgrid:  .res 85
tkbuf:    .res 16          ; 위 8 + 아래 8 (1비트)

.segment "CODE"

.segment "MODP"
lay_tab:  ; yc, yw, xc  (목업 V 표의 yc, yw, xc)
  .byte 2,12,7,  10,2,4,  6,16,10,  14,6,7
lay_bd:   .byte 22,22,4,4                 ; 伝言板 한 줄(목업 yi+2)
pal900:   .byte $0F,$12,$28,$30, $0F,$16,$2A,$30, $0F,$28,$24,$30, $0F,$2C,$28,$30
.segment "CODE"
big_pat:  ; 숫자 0~9, 5줄 × 3비트(왼쪽 = bit2)
  .byte 7,5,5,5,7, 2,6,2,2,7, 7,1,7,4,7, 7,1,7,1,7, 5,5,7,1,1
  .byte 7,4,7,1,7, 7,4,7,5,7, 7,1,2,2,2, 7,5,7,5,7, 7,5,7,1,7
  .byte 0,0,7,0,0          ; 10 = 「-」(시각을 아직 못 맞춤)
.segment "MODP"
sep_tile: .byte $08,$08,$08,$08,$08,$08,$08,$08
wd_glyph: .byte G_WD_SUN,G_WD_MON,27,28,29,30,31     ; 日月火水木金土
.segment "MODN"
st_names_lo: .byte <stn0,<stn1,<stn2,<stn3,<stn4
st_names_hi: .byte >stn0,>stn1,>stn2,>stn3,>stn4
st_bit: .byte 1, 2, 4, 8, 16, 0, 0, 0, 0, 0, 0
.if TRAFFIC
st_ord: .byte 0, 1, 5, 6, 7, 8, 9, 10, 2, 3, 4   ; 받는 순서(자리가 모자라면 뒤가 빠짐)
.endif
stn0: .byte "rt/", LANGS, "/quake.st",0
stn1: .byte "rt/", LANGS, "/stop.st",0
stn2: .byte "rt/", LANGS, "/special.st",0
stn3: .byte "s001", LANGS, ".st",0
stn4: .byte "s002", LANGS, ".st",0

; ---------------------------------------------------------------------
; $8000 뱅크 바꾸기(그림자 함께)
.segment "CODE"
set_prg:                   ; A = 아래, X = 위
  sta prg_lo
  sta PRG8_LO
  stx prg_hi
  stx PRG8_HI
  rts

; ---------------------------------------------------------------------
; 버튼·시간 (main 이 매 프레임)
idle_tick:
  FAR mic_tick             ; 2P 마이크 톡톡 → 700 (mic.s)
  lda mode900
  beq @normal
  ; 900: 아무 버튼(1P·2P) → 100
  lda padnew
  ora padnew2
  beq :+
  jmp exit_900
: rts
@normal:
  lda pidx                 ; 알람·おやすみ·時報 화면, 글자 입력 중(키보드)은 대기화면으로 넘어가지 않음(목업과 같음)
  cmp #RING_IDX
  beq @x
  cmp #OYA_IDX
  beq @x
  cmp #JH_IDX
  beq @x
  cmp #KB_IDX
  beq @kb
  cmp #KN_IDX
  beq @kb
  cmp #KN2_IDX
  bne @kb2
@kb:
  lda padnew               ; 키보드: 버튼은 받되 시간은 세지 않음(SELECT 대기화면은 그대로)
  and #BTN_SELECT
  beq @x
  jmp enter_900
@kb2:
  lda padnew
  ora padnew2
  beq :+
  lda #0
  sta idle_s
  sta idle_s+1
  lda padnew
  and #BTN_SELECT          ; SELECT = 대기화면 (START 는 페이지 번호 입력)
  beq :+
  jmp enter_900
: lda idle_lim
  ora idle_lim+1
  beq :+                   ; OFF
  lda idle_s+1
  cmp idle_lim+1
  bcc :+
  bne @go9
  lda idle_s
  cmp idle_lim
  bcc :+
@go9:
  jmp enter_900
: rts
@x:
  rts

; 대기까지 시간(800): idle_i 0~6 → idle_lim(초)
idle_mins: .byte 0,1,2,3,5,10,30
idle_set:
  ldx idle_i
  lda idle_mins,x
  sta tmp
  lda #0
  sta idle_lim
  sta idle_lim+1
  ldx tmp
  beq :+++
: clc
  lda idle_lim
  adc #60
  sta idle_lim
  bcc :+
  inc idle_lim+1
: dex
  bne :--
: rts

; tick_clock 이 1초마다
idle_second:
  inc idle_s
  bne :+
  inc idle_s+1
: lda mode900
  beq :+
  lda #1
  sta clk_dirty            ; 콜론 깜빡임
  FAR orb_tick             ; 작은 이동(8초마다)
: rts

; tick_clock 이 1분마다
idle_minute:
  lda mode900
  bne :+
  rts
: inc lay_min
  lda lay_min
  cmp #10
  bcc :+
  lda #0
  sta lay_min
  lda lay
  clc
  adc #1
  and #3
  sta lay
  FAR idle_redraw
  rts
: lda day_d
  cmp idle_drawn_day
  beq :+
  FAR idle_redraw
  rts          ; 날짜가 바뀜
: rts

; ---------------------------------------------------------------------
enter_900:
  lda #1
  sta mode900
  lda #0
  sta lay_min
  sta padnew               ; 들어온 그 A 로 바로 나가지 않게
  sta padnew2
  FAR idle_redraw
  rts

; 900 을 끝내기(화면은 부르는 쪽이 그림)
idle_leave:
  sei
  sta IRQ_DIS
  lda #0
  sta mode900
  sta idle_s
  sta idle_s+1
  sta orb_x                ; 작은 이동은 900 에서만
  sta orb_y
  sta NT1_BANK             ; $2400 = $2000 과 같은 CIRAM
  sta NT1_CTRL
  rts

exit_900:
  jsr idle_leave
  FAR set_from_topic       ; 메뉴에서 보던 주제에 커서
  lda #IDX_MENU
  sta pidx
  lda #0
  sta sel
  jsr reset_act
  jmp load_page

; 화면 전부 다시 그리기(화면 끔)
.segment "MODP"
idle_redraw:
  lda #0                   ; 다시 그리면 작은 이동은 처음 자리부터(스프라이트·스크롤이 어긋나지 않게)
  sta orb_x
  sta orb_y
  sei
  sta IRQ_DIS
  lda #0
  sta nmi_ready
  jsr wait_vblank_raw
  lda #0
  sta PPUMASK
  ; 팔레트
  lda #$3F
  sta PPUADDR
  lda #0
  sta PPUADDR
  ldx #0
: lda pal900,x
  sta PPUDATA
  inx
  cpx #16
  bne :-
  ldx #0
: lda spr_pal,x
  sta PPUDATA
  inx
  cpx #16
  bne :-
  ldx #0
: lda pal900+4,x
  sta palcopy,x
  inx
  cpx #12
  bne :-
  ; 네임테이블 $2400 = CIRAM 2쪽, 확장 속성 FPGA-RAM 2번째 1K
  lda #1
  sta NT1_BANK
  lda #%00000111
  sta NT1_CTRL
  ; 두 네임테이블·확장 속성 비우기
  lda #$20
  jsr clear_nt
  lda #$24
  jsr clear_nt
  ; 스프라이트 숨김(900 에서는 OAM DMA 를 안 하므로 여기서 한 번)
  lda #0                   ; 660 미터를 그만 그림(안 그러면 작은 이동 때 OAM 과 함께 미터가 올라감, 12/26)
  sta mus_pg
  lda #$FF
  ldx #0
: sta oam,x
  inx
  bne :-
  lda #0
  sta OAMADDR
  lda #>oam
  sta OAMDMA
  ; CHR 뱅크 1: 큰 시계·아이콘·나눔 줄
  lda #1
  sta CHR0_LO
  lda #>(T_BIG*16)
  sta PPUADDR
  lda #<(T_BIG*16)
  sta PPUADDR
  lda #<big_tiles
  sta src
  lda #>big_tiles
  sta src+1
  ldx #BIG_N
: jsr up_1bpp
  dex
  bne :-
  lda #>(T_WICON*16)
  sta PPUADDR
  lda #<(T_WICON*16)
  sta PPUADDR
  lda #<wicon_tiles
  sta src
  lda #>wicon_tiles
  sta src+1
  lda #<(20*16)
  sta cnt
  lda #>(20*16)
  sta cnt+1
  jsr copy_to_ppu
  lda #>(T_SEP*16)
  sta PPUADDR
  lda #<(T_SEP*16)
  sta PPUADDR
  lda #<sep_tile
  sta src
  lda #>sep_tile
  sta src+1
  jsr up_1bpp
  ; --- 글자
  lda #0
  sta dyn
  sta dyn+1
  lda day_d
  sta idle_drawn_day
  jsr draw_idle
  ; --- 전광판 처음 상태: 빈 고리, 64열 확장 속성
  jsr tk_init
  ; 시계 첫 그림
  jsr build_clock
  jsr write_clock
  ; 켜기
  lda #0
  sta tk_ready
  lda #IRQ_LINE
  sta IRQ_LATCH
  sta IRQ_EN
  lda #%10001000
  sta irq_ctrl
  lda #0
  sta irq_x
  FAR ch_900               ; 알릴 것이 있으면 테레코 얼굴(스프라이트)
  lda #0
  sta OAMADDR
  lda #>oam
  sta OAMDMA
  jsr wait_vblank_raw
  lda #0
  sta PPUSCROLL
  sta PPUSCROLL
  lda #%10001000
  sta PPUCTRL
  lda #%00011110
  sta PPUMASK
  lda #1
  sta nmi_ready
  cli
  rts

wait_vblank_raw:
  bit PPUSTATUS
: bit PPUSTATUS
  bpl :-
  rts

; A = 네임테이블 위 바이트($20 / $24). 확장 속성($5000 / $5400)도
clear_nt:
  pha
  sta PPUADDR
  lda #0
  sta PPUADDR
  pla
  and #$04
  ora #>EXT
  sta tmp+1
  lda #0
  sta tmp
  ldx #4
  ldy #0
: lda #0
  sta PPUDATA
  sta (tmp),y
  iny
  bne :-
  inc tmp+1
  dex
  bne :-
  rts

; src 의 8바이트(1비트) → PPU 타일 1개(위 판만), src += 8
up_1bpp:
  ldy #0
: lda (src),y
  sta PPUDATA
  iny
  cpy #8
  bne :-
  lda #0
  ldy #8
: sta PPUDATA
  dey
  bne :-
  clc
  lda src
  adc #8
  sta src
  bcc :+
  inc src+1
: rts

; ---------------------------------------------------------------------
; 배치 표에서 yc, yw, xc → pcnt(yc), pbase(yw), pcol(xc) 대신 전용 변수
lay_get:
  lda lay
  asl
  clc
  adc lay
  tax
  rts

draw_idle:
  jsr lay_get
  ; --- 지역 이름 (노랑, 가운데)
  jsr lay_get
  lda lay_tab,x
  sta trow
  jsr rg_on_900            ; 받은 지역 목록이 있으면 고른 지역 이름
  bcs :+
  jmp @locdone
: lda #6
  jsr set_color
  jsr lay_get
  lda lay_tab,x
  sta trow
  lda loc_name
  lsr
  sta tmp
  lda #16
  sec
  sbc tmp
  sta tcol
  lda #<(loc_name+1)
  sta gp
  lda #>(loc_name+1)
  sta gp+1
  ldx loc_name
@loc:
  txa
  pha
  lda gp
  clc
  adc #8
  sta gq
  lda gp+1
  adc #0
  sta gq+1
  jsr put_col
  clc
  lda gp
  adc #16
  sta gp
  bcc :+
  inc gp+1
: pla
  tax
  dex
  bne @loc
@locdone:
  ; --- 시계 자리 확장 속성(팔레트 3, 뱅크 1) + 주소
  jsr lay_get
  lda lay_tab,x            ; yc
  clc
  adc #2
  sta trow
  lda lay_tab+2,x
  sta tcol
  jsr rc_addr              ; tmp = 네임테이블 안 위치
  lda tmp
  sta clk_addr
  lda tmp+1
  ora #$20
  sta clk_addr+1
  lda tmp+1
  ora #>EXT
  sta tmp+1
  ldx #5
@cr:
  ldy #0
  lda #$C1
: sta (tmp),y
  iny
  cpy #17
  bne :-
  clc
  lda tmp
  adc #32
  sta tmp
  bcc :+
  inc tmp+1
: dex
  bne @cr
  ; --- 날짜 「12月24日（木）」 (흰, 가운데). 시각을 못 맞췄으면 비워 두고, 맞추면 다음 분에 다시 그림
  lda clock_ok
  bne :+
  lda #$FF
  sta idle_drawn_day
  jmp @bd
: lda #7
  jsr set_color
  ldx #0
  lda day_m
  clc
  jsr tb_num
  lda #G_TSUKI
  jsr tb_put
  lda day_d
  clc
  jsr tb_num
  lda #G_HI
  jsr tb_put
  lda #25                  ; （
  jsr tb_put
  stx ttmp
  jsr weekday
  tay
  ldx ttmp
  lda wd_glyph,y
  jsr tb_put
  lda #26                  ; ）
  jsr tb_put
  jsr tb_end
  jsr lay_get
  lda lay_tab,x
  clc
  adc #8
  sta trow
  jsr gb_date_line         ; 날짜 + 오늘 ごみ 종류
@bd:
  ; --- 伝言板 최신 글
  ldx lay
  lda lay_bd,x
  sta trow
  FAR bd_line_900
  ; --- 날씨 3칸
  lda wx_ok
  bne :+
  rts
: lda #0
  sta pcnt
@panel:
  jsr draw_panel
  inc pcnt
  lda pcnt
  cmp #3
  bne @panel
  rts

; trow, tcol → tmp = trow*32 + tcol
rc_addr:
  lda trow
  sta tmp
  lda #0
  sta tmp+1
  .repeat 5
  asl tmp
  rol tmp+1
  .endrepeat
  lda tmp
  ora tcol
  sta tmp
  rts

; 요일(0 = 日). 2000-01-01 은 토요일. 날 수 = 365y + 윤년 수 + 그 해 날
weekday:
  ; 간단히: Zeller 대신 2000년부터 센다
  lda #6                   ; 2000-01-01 토
  sta ttmp2
  ldx #0
@y:
  cpx year
  beq @m
  txa
  and #3
  beq :+
  lda #1                   ; 365 = 52주 + 1
  bne :++
: lda #2
: clc
  adc ttmp2
  jsr mod7
  sta ttmp2
  inx
  jmp @y
@m:
  ldx #0
@ml:
  inx
  cpx day_m
  beq @d
  lda mdays-1,x
  cpx #2
  bne :+
  lda year
  and #3
  bne :+
  lda #29
  bne :++
: lda mdays-1,x
: clc
  adc ttmp2
  jsr mod7
  sta ttmp2
  jmp @ml
@d:
  lda day_d
  sec
  sbc #1
  clc
  adc ttmp2
  jsr mod7
  rts
mod7:
: cmp #7
  bcc :+
  sbc #7
  bcs :-
: rts

; --- 날씨 한 칸 (pcnt = 0 いま, 1 きょう, 2 あす)
panel_label: .byte 42,43,$FF,0,  44,45,46,$FF,  47,48,$FF,0
; cond_tab(아이콘별 날씨 글자 2개까지)는 gen_assets.mjs 가 언어별로(12/27)
draw_panel:
  ; x0 = 2 + 10i
  lda pcnt
  asl
  sta tmp
  asl
  asl
  clc
  adc tmp
  adc #2
  sta pbase
  ; 칸 나눔 줄 (i > 0): x0-1, yw ~ yw+7
  lda pcnt
  beq @nosep
  jsr lay_get
  lda lay_tab+1,x
  sta trow
  ldx pbase
  dex
  stx tcol
  ldx #8
: txa
  pha
  jsr rc_addr
  lda tmp+1
  ora #$20
  sta PPUADDR
  lda tmp
  sta PPUADDR
  lda #T_SEP
  sta PPUDATA
  lda tmp+1
  ora #>EXT
  sta tmp+1
  ldy #0
  lda #$01                 ; 팔레트 0(파랑), 뱅크 1
  sta (tmp),y
  inc trow
  pla
  tax
  dex
  bne :-
@nosep:
  ; --- 이름표 (하늘)
  lda #5
  jsr set_color
  lda pcnt
  asl
  asl
  tax
  ldy #0
: lda panel_label,x
  sta tbuf,y
  inx
  iny
  cmp #$FF
  bne :-
  jsr lay_get
  lda lay_tab+1,x
  sta trow
  jsr center_put
  ; --- 데이터 위치: いま·きょう = 오늘 날짜의 D 항목, あす = 그다음
  jsr find_today           ; A = 오늘 항목 번호(없으면 $FF)
  cmp #$FF
  bne :+
  rts
: ldx pcnt
  cpx #2
  bne :+
  clc
  adc #1
: cmp wxbuf+18
  bcc :+
  rts                      ; 자료 없음
: sta tmp
  asl
  clc
  adc tmp
  asl                      ; ×6
  clc
  adc #20
  sta wx_e                 ; D 항목 위치 [m,d,icon,hi,lo,pop]
  ; あす: 주간 예보에 같은 날이 있으면 그쪽(최고·최저가 들어 있음). 주간 [m,d,요일,icon,hi,lo,pop] 은 +1 하면 D 와 자리가 같음
  lda pcnt
  cmp #2
  bne @dpos
  ldx wx_e
  lda wxbuf,x
  sta hl_a
  lda wxbuf+1,x
  sta hl_b
  lda wxbuf+18
  asl
  clc
  adc wxbuf+18
  asl
  sta tmp
  lda wxbuf+19
  asl
  asl
  clc
  adc tmp
  adc #20
  tax                      ; N
  lda wxbuf,x
  sta tmp+1
  inx
@wk:
  lda tmp+1
  beq @dpos
  lda wxbuf,x
  cmp hl_a
  bne :+
  lda wxbuf+1,x
  cmp hl_b
  bne :+
  inx
  stx wx_e
  jmp @dpos
: txa
  clc
  adc #7
  tax
  dec tmp+1
  jmp @wk
@dpos:
  ; --- 아이콘 + 날씨 글자
  ldx wx_e
  lda wxbuf+2,x
  cmp #6
  bcc :+
  lda #0
: sta wx_i                 ; 아이콘 번호
  ; 글자
  lda #7
  jsr set_color
  lda wx_i
  asl
  tax
  ldy #0
  lda cond_tab,x
  sta tbuf
  lda cond_tab+1,x
  sta tbuf+1
  lda #$FF
  sta tbuf+2
  jsr tbuf_cols
  clc
  adc #2                   ; 아이콘 폭
  sta tmp
  lda #9
  sec
  sbc tmp
  lsr
  clc
  adc pbase
  sta tcol
  jsr lay_get
  lda lay_tab+1,x
  clc
  adc #2
  sta trow
  ; 아이콘 4타일
  lda wx_i
  beq @noicon
  jsr put_icon
@noicon:
  inc tcol
  inc tcol
  jsr put_tbuf
  ; --- 기온
  jsr lay_get
  lda lay_tab+1,x
  clc
  adc #4
  sta trow
  lda pcnt
  bne @hilo
  ; いま: 지금 기온(노랑)
  lda #6
  jsr set_color
  lda wxbuf+16
  ldx #0
  jsr tb_temp
  jsr tb_end
  jsr center_put
  jmp @pop
@hilo:
  ; 최고(빨강)/최저(하늘): 각각 따로 써야 하므로 폭을 먼저 셈
  ldx wx_e
  lda wxbuf+3,x
  ldx #0
  jsr tb_temp
  stx hl_a                 ; 최고 글자 수
  lda #34                  ; /
  jsr tb_put
  stx hl_b
  ldy wx_e
  lda wxbuf+4,y
  jsr tb_temp
  jsr tb_end
  jsr tbuf_cols
  sta tmp
  lda #9
  sec
  sbc tmp
  bcs :+
  lda #0
: lsr
  clc
  adc pbase
  sta tcol
  ; 한 글자씩 색을 바꿔 쓰기
  ldx #0
@hl:
  lda tbuf,x
  cmp #G_END
  beq @pop
  txa
  pha
  cpx hl_a
  bcs :+
  lda #2                   ; 빨강
  bne :+++
: cpx hl_b
  bcs :+
  lda #7                   ; 흰 「/」
  bne :++
: lda #5                   ; 하늘
: jsr set_color
  pla
  pha
  tax
  lda tbuf,x
  jsr put_glyph
  pla
  tax
  inx
  bne @hl
@pop:
  ; --- 강수 (초록) 「降水50%」
  lda #4
  jsr set_color
  lda pcnt
  bne :+
  jsr cur_pop
  jmp :++
: ldx wx_e
  lda wxbuf+5,x
: cmp #101
  bcc :+
  rts
: pha
  ldx #0
  lda #35                  ; 降
  jsr tb_put
  lda #28                  ; 水
  jsr tb_put
  pla
  clc
  jsr tb_num
  lda #33                  ; %
  jsr tb_put
  jsr tb_end
  jsr lay_get
  lda lay_tab+1,x
  clc
  adc #6
  sta trow
  jmp center_put

; tbuf 를 칸(pbase, 폭 9) 가운데에
center_put:
  jsr tbuf_cols
  sta tmp
  lda #9
  sec
  sbc tmp
  bcs :+
  lda #0
: lsr
  clc
  adc pbase
  sta tcol
  jmp put_tbuf

; 기온 s8 → tbuf,x 「-3℃」. 없음($80) → 「-」
tb_temp:
  cmp #$80
  bne :+
  lda #G_DASH
  jmp tb_put
: cmp #$80
  bcc :+
  eor #$FF
  clc
  adc #1
  pha
  lda #G_DASH
  jsr tb_put
  pla
: clc
  jsr tb_num
  lda #32                  ; ℃
  jmp tb_put

; 아이콘(wx_i) 2×2 를 (tcol, trow)
put_icon:
  lda wx_i
  sec
  sbc #1
  asl
  asl
  clc
  adc #T_WICON
  sta ttmp2
  lda #0
  sta ttmp3
@r:
  jsr rc_addr
  lda tmp+1
  ora #$20
  sta PPUADDR
  lda tmp
  sta PPUADDR
  lda ttmp2
  sta PPUDATA
  clc
  adc #1
  sta PPUDATA
  adc #1
  sta ttmp2
  lda tmp+1
  ora #>EXT
  sta tmp+1
  ldy #0
  lda #$C1
  sta (tmp),y
  iny
  sta (tmp),y
  inc trow
  inc ttmp3
  lda ttmp3
  cmp #2
  bne @r
  dec trow
  dec trow
  rts

; 지금 강수확률(오늘·지금 시각 이하의 마지막 6시간 칸) → A (없으면 255)
cur_pop:
  lda #255
  sta ttmp2
  lda wxbuf+19
  beq @end
  sta ttmp3
  lda wxbuf+18
  asl
  clc
  adc wxbuf+18
  asl
  clc
  adc #20
  tax
  lda wxbuf+3,x
  sta ttmp2
@l:
  lda wxbuf,x
  cmp day_m
  bne @n
  lda wxbuf+1,x
  cmp day_d
  bne @n
  lda hour
  cmp wxbuf+2,x
  bcc @n
  lda wxbuf+3,x
  sta ttmp2
@n:
  inx
  inx
  inx
  inx
  dec ttmp3
  bne @l
@end:
  lda ttmp2
  rts

; 알람·時報 화면 줄: 「東京　曇り 7℃」(흰). tcol·trow 는 부르는 쪽이. → A = 지금 강수확률(없으면 255)
wx_ring_line:
  lda #7
  jsr set_color
  lda rg_ok
  beq @wx
  jsr rg_prep
  jsr cur_short
  lda nt
  ldx nt+1
  jsr put_str
  jsr map_rom_cur
  inc tcol                 ; 전각 한 칸 띄움
  inc tcol
@wx:
  lda #7
  jsr set_color
  jsr find_today
  cmp #$FF
  beq @none
  cmp wxbuf+18
  bcs @none
  sta tmp
  asl
  clc
  adc tmp
  asl
  clc
  adc #20
  tax
  lda wxbuf+2,x            ; 아이콘 → 날씨 글자
  cmp #6
  bcc :+
  lda #0
: asl
  tax
  lda cond_tab,x
  sta tbuf
  lda cond_tab+1,x
  sta tbuf+1
  lda #$FF
  sta tbuf+2
  lda tbuf
  cmp #$FF
  beq :+
  jsr put_tbuf
  inc tcol
: ldx #0                   ; 지금 기온
  lda wxbuf+16
  jsr tb_temp
  jsr tb_end
  jsr put_tbuf
  jmp cur_pop
@none:
  lda #255
  rts

; ---------------------------------------------------------------------
; 큰 시계: clkgrid(칸 있음) → clkbuf(타일)
.segment "CODE"
build_clock:
  ldx #84
  lda #0
: sta clkgrid,x
  dex
  bpl :-
  ; 시 십·일, 분 십·일 (900 에서 시각을 아직 못 맞췄으면 「--:--」)
  lda clock_ok
  bne @ok
  lda mode900
  beq @ok
  lda #10
  ldy #0
  jsr big_digit
  lda #10
  ldy #4
  jsr big_digit
  lda #10
  ldy #10
  jsr big_digit
  lda #10
  ldy #14
  jsr big_digit
  jmp @colon
@ok:
  lda hour
  jsr two_digits           ; ttmp2 = 십, ttmp3 = 일
  lda ttmp2
  ldy #0
  jsr big_digit
  lda ttmp3
  ldy #4
  jsr big_digit
  lda min
  jsr two_digits
  lda ttmp2
  ldy #10
  jsr big_digit
  lda ttmp3
  ldy #14
  jsr big_digit
@colon:
  ; 콜론 (초가 짝수일 때). 켤 때 받는 중에는 두 점 다 — NMI 가 하나씩 지움
  lda ld_blink
  bne :+
  lda secs
  and #1
  bne :++
: lda #1
  sta clkgrid+17*1+8
  sta clkgrid+17*3+8
: ; 타일 고르기
  ldx #0                   ; 위치
@cell:
  lda clkgrid,x
  bne :+
  lda #T_BIG
  sta clkbuf,x
  jmp @next
: lda #0
  sta tmp
  ; N
  cpx #17
  bcc :+
  lda clkgrid-17,x
  beq :+
  lda #1
  ora tmp
  sta tmp
: ; S
  cpx #68
  bcs :+
  lda clkgrid+17,x
  beq :+
  lda #2
  ora tmp
  sta tmp
: ; W
  jsr col_of               ; A = 열
  sta tmp+1
  cmp #0
  beq :+
  lda clkgrid-1,x
  beq :+
  lda #4
  ora tmp
  sta tmp
: ; E
  lda tmp+1
  cmp #16
  beq :+
  lda clkgrid+1,x
  beq :+
  lda #8
  ora tmp
  sta tmp
: ; 모서리: 시계 숫자 사이는 1칸 이상 떨어져 있어 대각선만 보면 됨(가장자리 넘김 막기)
  cpx #17
  bcc @nonw
  lda tmp+1
  beq @nonw
  lda clkgrid-18,x
  beq @nonw
  lda #16
  ora tmp
  sta tmp
@nonw:
  cpx #17
  bcc @none
  lda tmp+1
  cmp #16
  beq @none
  lda clkgrid-16,x
  beq @none
  lda #32
  ora tmp
  sta tmp
@none:
  cpx #68
  bcs @nosw
  lda tmp+1
  beq @nosw
  lda clkgrid+16,x
  beq @nosw
  lda #64
  ora tmp
  sta tmp
@nosw:
  cpx #68
  bcs @nose
  lda tmp+1
  cmp #16
  beq @nose
  lda clkgrid+18,x
  beq @nose
  lda #128
  ora tmp
  sta tmp
@nose:
  ldy tmp
  lda big_map,y
  clc
  adc #T_BIG
  sta clkbuf,x
@next:
  inx
  cpx #85
  beq :+
  jmp @cell
: rts

col_of:                    ; X(0~84) % 17 → A
  txa
: cmp #17
  bcc :+
  sbc #17
  bcs :-
: rts

two_digits:
  ldy #0
: cmp #10
  bcc :+
  sbc #10
  iny
  bne :-
: sta ttmp3
  sty ttmp2
  rts

; 숫자 A 를 clkgrid 열 Y 에
big_digit:
  sty pcol
  sta tmp
  asl
  asl
  clc
  adc tmp                  ; ×5
  tax                      ; big_pat 위치
  lda pcol
  sta tmp+1                ; clkgrid 위치(줄 처음 + 열)
  ldy #5
@r:
  lda big_pat,x
  sta tmp
  txa
  pha
  ldx tmp+1
  lda tmp
  and #4
  beq :+
  lda #1
  sta clkgrid,x
: lda tmp
  and #2
  beq :+
  lda #1
  sta clkgrid+1,x
: lda tmp
  and #1
  beq :+
  lda #1
  sta clkgrid+2,x
: pla
  tax
  inx
  lda tmp+1
  clc
  adc #17
  sta tmp+1
  dey
  bne @r
  rts

; 화면 꺼짐에서 시계 쓰기
write_clock:
  lda clk_addr+1
  sta cw+1
  lda clk_addr
  sta cw
  ldx #0
  ldy #5
@r:
  lda cw+1
  sta PPUADDR
  lda cw
  sta PPUADDR
  .repeat 17
  lda clkbuf,x
  sta PPUDATA
  inx
  .endrepeat
  clc
  lda cw
  adc #32
  sta cw
  bcc :+
  inc cw+1
: dey
  beq :+
  jmp @r
: rts

; ---------------------------------------------------------------------
; 전광판
.segment "MODP"
tk_init:
  ; 26~27행 64열의 확장 속성: 팔레트 1, 뱅크 1 (열을 쓸 때 팔레트도 다시 씀)
  ldx #0
: lda #$41
  sta EXT+TK_ROW*32,x
  sta EXT+$400+TK_ROW*32,x
  inx
  cpx #64
  bne :-
  ; 고리 타일 번호: 열 c → 위 c*2, 아래 c*2+1 (네임테이블은 고정)
  lda #$23
  sta PPUADDR
  lda #$40
  sta PPUADDR
  ldx #0
: txa
  asl
  sta PPUDATA
  inx
  cpx #32
  bne :-
  ldx #0
: txa
  asl
  ora #1
  sta PPUDATA
  inx
  cpx #32
  bne :-
  lda #$27
  sta PPUADDR
  lda #$40
  sta PPUADDR
  ldx #32
: txa
  asl
  sta PPUDATA
  inx
  cpx #64
  bne :-
  ldx #32
: txa
  asl
  ora #1
  sta PPUDATA
  inx
  cpx #64
  bne :-
  ; 고리 타일 비우기(CHR 뱅크 1, 0~127)
  lda #1
  sta CHR0_LO
  lda #0
  sta PPUADDR
  sta PPUADDR
  ldx #0
  ldy #8
: sta PPUDATA
  inx
  bne :-
  dey
  bne :-
  lda #0
  sta tk_x
  sta tk_x+1
  sta tk_seg
  sta tk_ready
  lda #32
  sta tk_next
  lda #$FC                 ; 처음 4열 띄우기(조각 사이와 같게 음수 열부터)
  sta tk_c
  rts

; 다음 열 준비 (main·net_idle 이 부름). 화면에 안 보이는 열만
.segment "CODE"
tk_prep:
  lda mode900
  beq @no
  lda tk_ready
  bne @no
  lda tk_on
  beq @no
  ; 필요한 열 = (tk_x/8 + 32) & 63 이 tk_next 일 때만
  lda tk_x+1
  lsr
  lda tk_x
  ror
  lsr
  lsr
  clc
  adc #32
  and #63
  cmp tk_next
  bne @no
  ; 조각 열 또는 빈 열
  lda tk_c
  bmi @blank
  ldx tk_seg
  cmp st_cols,x
  bcc @strip
  ; 조각 끝 → 4열 띄우고 다음 조각
  lda #$FC
  sta tk_c
  inc tk_seg
  ldy st_n                 ; 읽은 조각(새 호·今日の絵)은 건너뜀 (목업 bcRead·spRead)
@adv:
  lda tk_seg
  cmp st_n
  bcc :+
  lda #0
  sta tk_seg
: ldx tk_seg
  lda st_sb,x
  and rd_flags
  beq @blank
  inc tk_seg
  dey
  bne @adv
@blank:
  ldx #15
  lda #0
: sta tkbuf,x
  dex
  bpl :-
  inc tk_c
  lda #1
  sta tk_ready
@no:
  rts
@strip:
  ; 조각 뱅크를 잠깐 $8000 에
  lda prg_lo
  pha
  lda prg_hi
  pha
  lda tk_bank
  ldx #$80
  jsr set_prg
  ldx tk_seg
  lda st_colr,x
  clc
  adc #1
  lsr
  ror
  ror
  and #$C0
  ora #1
  sta tk_pal
  lda st_lo,x
  sta gp
  lda st_hi,x
  sta gp+1
  ; 위 타일 번호 = (gp)+16+c, 아래 = +16+cols+c
  lda tk_c
  clc
  adc #16
  tay
  lda (gp),y
  jsr tk_tile_ptr
  ldy #0
: lda (gq),y
  sta tkbuf,y
  iny
  cpy #8
  bne :-
  ldx tk_seg
  lda tk_c
  clc
  adc st_cols,x
  adc #16
  tay
  lda (gp),y
  jsr tk_tile_ptr
  ldy #0
: lda (gq),y
  sta tkbuf+8,y
  iny
  cpy #8
  bne :-
  pla
  tax
  pla
  jsr set_prg
  inc tk_c
  lda #1
  sta tk_ready
  rts
; A = 조각 안 타일 번호 → gq = gp + 16 + cols*2 + 번호*16
tk_tile_ptr:
  sta gq
  lda #0
  sta gq+1
  .repeat 4
  asl gq
  rol gq+1
  .endrepeat
  ldx tk_seg
  lda st_cols,x
  asl
  sta tmp
  lda #0
  rol
  sta tmp+1
  clc
  lda gq
  adc tmp
  sta gq
  lda gq+1
  adc tmp+1
  sta gq+1
  clc
  lda gq
  adc gp
  sta gq
  lda gq+1
  adc gp+1
  sta gq+1
  clc
  lda gq
  adc #16
  sta gq
  bcc :+
  inc gq+1
: rts

; NMI: 900 화면 갱신(시계·전광판 열·스크롤)
nmi_900:
  lda orb_dma              ; 작은 이동으로 테레코 얼굴(스프라이트)도 옮김: 이 프레임은 OAM 만
  beq :+
  lda #0
  sta orb_dma
  sta OAMADDR
  lda #>oam
  sta OAMDMA
  jmp @scroll
: lda clk_dirty            ; 2 = main 이 만들어 둠
  cmp #2
  bne @tk
  jsr write_clock
  lda #0
  sta clk_dirty
  jmp @scroll              ; 같은 프레임에 전광판 열까지 쓰면 vblank 를 넘음
@tk:
  lda tk_ready
  beq @scroll
  ; CHR: 뱅크 1, 타일 tk_next*2
  lda #1
  sta CHR0_LO
  lda tk_next
  lsr
  lsr
  lsr
  sta PPUADDR
  lda tk_next
  asl
  asl
  asl
  asl
  asl
  sta PPUADDR
  ldx #0
: lda tkbuf,x
  sta PPUDATA
  inx
  cpx #8
  bne :-
  lda #0
  ldx #8
: sta PPUDATA
  dex
  bne :-
  ldx #8
: lda tkbuf,x
  sta PPUDATA
  inx
  cpx #16
  bne :-
  lda #0
  ldx #8
: sta PPUDATA
  dex
  bne :-
  ; 확장 속성(팔레트)
  lda tk_next
  and #31
  tax
  lda tk_next
  cmp #32
  lda tk_pal
  bcs :+
  sta EXT+TK_ROW*32,x
  sta EXT+TK_ROW*32+32,x
  jmp :++
: sta EXT+$400+TK_ROW*32,x
  sta EXT+$400+TK_ROW*32+32,x
: lda tk_c                 ; 빈 열이면 팔레트 상관없음
  lda tk_next
  clc
  adc #1
  and #63
  sta tk_next
  lda #0
  sta tk_ready
@scroll:
  lda ld_blink             ; 받는 중: 콜론 위·아래 점을 16프레임마다 번갈아(2바이트만 씀)
  beq @sc
  lda clkbuf+17*1+8
  sta clk_dot
  lda nmi_count
  and #16
  tax
  lda clk_addr             ; 위 점 = clk_addr + 32 + 8
  clc
  adc #32+8
  tay
  lda clk_addr+1
  adc #0
  sta PPUADDR
  sty PPUADDR
  lda clk_dot
  cpx #0
  beq :+
  lda #T_BIG
: sta PPUDATA
  lda clk_addr             ; 아래 점 = clk_addr + 96 + 8
  clc
  adc #96+8
  tay
  lda clk_addr+1
  adc #0
  sta PPUADDR
  sty PPUADDR
  lda #T_BIG
  cpx #0
  beq :+
  lda clk_dot
: sta PPUDATA
@sc:
  ; 한 칸 넘어가는 순간에는 다음 열이 써져 있어야 함
  lda tk_x
  and #7
  bne @adv
  lda tk_x+1
  lsr
  lda tk_x
  ror
  lsr
  lsr
  clc
  adc #32
  and #63
  cmp tk_next
  beq @hold
@adv:
  inc tk_x
  bne :+
  lda tk_x+1
  eor #1
  sta tk_x+1
:
@hold:
  lda tk_x
  sta irq_x
  lda tk_x+1
  and #1
  ora #%10001000
  sta irq_ctrl
  rts

irq_900:
  pha
  lda IRQ_EN               ; 읽기 = 확인
  lda irq_ctrl
  sta PPUCTRL
  lda irq_x
  sta PPUSCROLL
  lda #0
  sta PPUSCROLL
  pla
  rti

; ---------------------------------------------------------------------
; 전광판 조각 받기: 쓰지 않는 쪽 뱅크에 차례로. 없는 파일(404)은 건너뜀
.segment "MODN"
; 받은 조각 등록 때: A = st_bit. 새 호(8)·기념일(4) 조각이 바뀌었으면 「읽음」을 지움. X 는 그대로
rd_reg:
  stx tmp+1
  ldx st_first
  dex
  sta st_sb,x
  sta tmp
  and #$0C
  beq @x
  ldx #0
  cmp #8
  bne :+
  ldx #4
: ldy #12
  lda #0
  sta pw
@l:
  lda (nr),y
  cmp rd_crc,x
  beq :+
  inc pw
  sta rd_crc,x
: inx
  iny
  cpy #16
  bne @l
  lda pw
  beq @x
  lda tmp
  eor #$FF
  and rd_flags
  sta rd_flags
@x:
  ldx tmp+1
  rts

st_fid0:                   ; pcnt → ESP 파일 번호
.if TRAFFIC
  jmp st_fid
.else
  lda pcnt
  clc
  adc #ST_FID0
  rts
.endif
fetch_strips:
  lda #TK_RAM0
  sta st_bank
  lda tk_half              ; 쓰지 않는 쪽 8K ($8000 / $A000)
  eor #1
  sta st_half
  lsr
  lda #$80
  bcc :+
  lda #$A0
: sta nptr+1
  clc
  adc #$1E
  sta st_lim
  lda #0
  sta nptr
  sta pcnt                 ; 파일 번호 0~4
  sta st_first             ; 새 목록 개수
  sta st_hv
@f:
  ldx pcnt
.if TRAFFIC
  lda st_ord,x             ; 순서: 地震·정지 → 交通 → 기념일·새 호·한마디
  sta st_slot
  tax
  cpx #5
  bcc @fixed
  jsr trs_prep             ; 交通: 고른 노선이 평상시가 아닐 때만
  jcs @next
  jmp @dl
@fixed:
.endif
  lda st_names_lo,x
  sta src
  lda st_names_hi,x
  sta src+1
@dl:
  jsr st_fid0
  jsr download
  jcs @next                ; 없거나 실패 → 건너뜀
  jsr st_fid0
  jsr file_open
  jcs @next
  lda st_bank
  jsr map_ram
  lda nptr
  sta nr
  lda nptr+1
  sta nr+1
  ; 끝까지 읽기
@rd:
  lda #240
  jsr file_read
  jcs @close
  beq @eof0
  sta ncount
  lda st_bank
  jsr map_ram
  ldy #0
: lda RXBUF+3,y
  sta (nptr),y
  iny
  cpy ncount
  bne :-
  jsr rx_ack
  clc
  lda nptr
  adc ncount
  sta nptr
  bcc :+
  inc nptr+1
: lda nptr+1
  cmp st_lim
  bcs @close
  lda ncount
  cmp #240
  beq @rd
  jmp @eofc
@eof0:
  jsr rx_ack
@eofc:
  jsr file_close
  ; 머리 "FCST"
  lda st_bank              ; (기다리는 동안 전광판 준비가 뱅크를 바꿨을 수 있음)
  jsr map_ram
  ldy #0
  lda (nr),y
  cmp #'F'
  bne @next
  ldy #3
  lda (nr),y
  cmp #'T'
  bne @next
  ldx st_first
  lda nr
  sta st_lo,x
  lda nr+1
  sta st_hi,x
  ldy #8
  lda (nr),y
  sta st_cols,x
  iny
  lda (nr),y
  sta st_colr,x
  inc st_first
.if TRAFFIC
  ldx st_slot
.else
  ldx pcnt
.endif
  lda st_bit,x
  jsr rd_reg
  lda st_bit,x
  ora st_hv
  sta st_hv
  jmp @next
@close:
  jsr file_close
@next:
  inc pcnt
  lda pcnt
  cmp #NSTRIP_MAX
  jne @f
  ; 바꿔 달기 (IRQ·NMI 가 보기 전에 한 번에)
  lda st_hv
  sta st_have
  lda st_first
  beq :+
  sta st_n
  lda st_bank
  sta tk_bank
  lda st_half
  sta tk_half
  lda #1
  sta tk_on
  lda #0
  sta tk_seg
  lda #$FC
  sta tk_c
: jmp map_rom_cur

; main 루프·net_idle: 시계를 다시 만들 때가 되면
.segment "CODE"
idle_clock_main:
  lda mode900
  beq :+
  lda clk_dirty
  cmp #1
  bne :+
  jsr build_clock
  lda #2
  sta clk_dirty
: rts

; D 항목 중 오늘 날짜 → A = 번호 (없으면 $FF)
.segment "MODP"
find_today:
  ldx #20
  ldy #0
: cpy wxbuf+18
  bcs @none
  lda wxbuf,x
  cmp day_m
  bne @n
  lda wxbuf+1,x
  cmp day_d
  bne @n
  tya
  rts
@n:
  txa
  clc
  adc #6
  tax
  iny
  jmp :-
@none:
  lda #$FF
  rts
