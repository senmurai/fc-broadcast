; =====================================================================
;  810 Wi-Fi ネットワーク / 811 Wi-Fi設定(화면 키보드)  (main.s 에서 .include)
;   810 에 들어갈 때 주변 네트워크를 찾음(NETWORK_SCAN, 통신 모듈) → SSID·세기(強中弱) 목록 + 再検索
;   811: 목업 키보드(4줄 × 10 + Aa 記号 空白 削除 接続). 커서는 화살표 스프라이트
;   接続(START 또는 버튼): NETWORK_REGISTER(0번 자리, 켬) → 800 으로, 곧 받기
; =====================================================================

C_NETWORK_SCAN = 31
C_NETWORK_GET_SCANNED_DETAILS = 33
C_NETWORK_REGISTER = 36
R_NETWORK_SCAN_RESULT = 14
R_NETWORK_SCANNED_DETAILS = 15
WN_MAX = 21                ; 7줄 × 3쪽

; X = 네트워크 번호 → wnp = wn_ssid + 32*X (X 그대로). MODN·MODX 둘 다 써서 매크로
.macro WN_PTR
  txa
  lsr
  lsr
  lsr
  sta wnp+1
  txa
  asl
  asl
  asl
  asl
  asl
  clc
  adc #<wn_ssid
  sta wnp
  lda wnp+1
  adc #>wn_ssid
  sta wnp+1
.endmacro

.segment "ZEROPAGE"
wnp:      .res 2

.segment "BSS"
wn_n:     .res 1
wn_rssi:  .res WN_MAX
wn_len:   .res WN_MAX
wn_sel:   .res 1           ; 811 에서 쓰는 네트워크
kb_r:     .res 1
kb_c:     .res 1
kb_shift: .res 1
kb_sym:   .res 1
kb_len:   .res 1
wn_i:     .res 1
wn_cnt:   .res 1
wn_top:   .res 1           ; 지금 쪽의 첫 네트워크(0·7·14)
wn_rows:  .res 1           ; 지금 쪽의 네트워크 줄 수(그 아래 「再検索」)

.segment "WRAM"
wn_ssid:  .res WN_MAX*32
kb_text:  .res 64

; ---------------------------------------------------------------------
.segment "MODN"
; 찾기(동기, 최대 약 10초). 결과 wn_*
wifi_scan:
  lda #0
  sta wn_n
  sta wn_top
  lda #C_NETWORK_SCAN
  jsr tx_cmd1
  jcs @end
  lda #<600
  ldx #>600
  jsr set_tmo
  lda #R_NETWORK_SCAN_RESULT
  jsr rx_wait
  jcs @end
  lda RXBUF+2
  pha
  jsr rx_ack
  pla
  cmp #$80
  jcs @end                 ; 실패(-2)
  cmp #WN_MAX+1
  bcc :+
  lda #WN_MAX
: sta wn_cnt
  lda #0
  sta wn_i                 ; 번호
@d:
  lda wn_i
  cmp wn_cnt
  beq @end
  lda #C_NETWORK_GET_SCANNED_DETAILS
  sta TXBUF+1
  lda wn_i
  sta TXBUF+2
  ldx #3
  jsr tx_send
  bcs @end
  lda #<60
  ldx #>60
  jsr set_tmo
  lda #R_NETWORK_SCANNED_DETAILS
  jsr rx_wait
  bcs @end
  lda RXBUF
  cmp #10
  bcc @skip
  ldx wn_n
  lda RXBUF+3
  sta wn_rssi,x
  lda RXBUF+9
  cmp #33
  bcc :+
  lda #32
: sta wn_len,x
  beq @skip                ; 이름 없는(숨은) 네트워크
  ; 이름 → wn_ssid + 32*n
  sta tmp2+1               ; 길이
  WN_PTR
  ldx #0
: txa
  tay
  lda RXBUF+10,x
  sta (wnp),y
  inx
  cpx tmp2+1
  bne :-
  inc wn_n
@skip:
  jsr rx_ack
  inc wn_i
  jmp @d
@end:
  rts

; 등록: wn_sel 의 SSID 와 kb_text (0번 자리, 켬)
wifi_register:
  lda #C_NETWORK_REGISTER
  sta TXBUF+1
  lda #0
  sta TXBUF+2
  lda #1
  sta TXBUF+3
  ldx wn_sel
  lda wn_len,x
  sta TXBUF+4
  sta tmp+1
  WN_PTR
  ldx #0
: cpx tmp+1
  beq :+
  txa
  tay
  lda (wnp),y
  sta TXBUF+5,x
  inx
  jmp :-
: ; 비밀번호
  txa
  clc
  adc #5
  tax
  lda kb_len
  sta TXBUF,x
  inx
  ldy #0
: cpy kb_len
  beq :+
  lda kb_text,y
  sta TXBUF,x
  inx
  iny
  jmp :-
: jmp tx_send

; ---------------------------------------------------------------------
.segment "MODY"
kb_low:  .byte "1234567890qwertyuiopasdfghjkl-zxcvbnm_.@"
kb_symc: .byte "!#$%&*+=?/()[]{}<>:;~^|'",$22,"`,          "

; 810 에 들어갈 때(화면 그리기 전): 찾기
wn_on_go:
  lda pidx
  cmp #WN_IDX
  bne @no
  lda #0                   ; 「受信中…」
  jsr show_note
  FAR wifi_scan
  lda #$FF
  jsr show_note
@no:
  lda pidx
  cmp #KB_IDX
  bne :+
  lda #0
  sta kb_r
  sta kb_c
  sta kb_shift
  sta kb_sym
  sta kb_len
: rts

; 810 그리기: SSID(흰), 세기(하늘), 再検索
wn_overlay:
  lda #<asc810
  sta asct
  lda #>asc810
  sta asct+1
  lda #0
  sta pbase
  lda wn_n                 ; 이 쪽 줄 수 = min(7, wn_n - wn_top)
  sec
  sbc wn_top
  bcs :+
  lda #0
: cmp #7
  bcc :+
  lda #7
: sta wn_rows
@row:
  lda pbase
  cmp wn_rows
  bne :+
  jmp @rescan
: asl
  clc
  adc #6
  sta trow
  lda #4
  sta tcol
  lda #7
  jsr set_color
  ; 이름(최대 20자)
  lda pbase
  clc
  adc wn_top
  tax
  WN_PTR
  lda #0
  sta pw                   ; SSID 안 위치
  lda wn_len,x
  cmp #21
  bcc :+
  lda #20
: sta pcnt
: lda pcnt
  beq :+
  ldy pw
  lda (wnp),y
  jsr put_ascii
  inc pw
  dec pcnt
  jmp :-
: ; 세기: RSSI 절댓값 < 60 強, < 75 中, 그 밖 弱
  lda #5
  jsr set_color
  lda pbase
  clc
  adc wn_top
  tax
  lda wn_rssi,x
  ldy #G_KYOU
  cmp #60
  bcc :+
  ldy #60                  ; 中
  cmp #75
  bcc :+
  ldy #G_JAKU
: ldx #0
  tya
  jsr tb_put
  jsr tb_end
  lda #30
  jsr put_tbuf_right
  ; 링크
  lda pbase
  asl
  asl
  tax
  lda #2
  sta links,x
  lda trow
  sta links+1,x
  lda #<811
  sta links+2,x
  lda #>811
  sta links+3,x
  inc pbase
  jmp @row
@rescan:
  ; 「再検索」
  lda pbase
  asl
  clc
  adc #6
  sta trow
  lda #4
  sta tcol
  lda #7
  jsr set_color
  lda #<wn_rescan
  ldx #>wn_rescan
  jsr put_phrase
  lda pbase
  asl
  asl
  tax
  lda #2
  sta links,x
  lda trow
  sta links+1,x
  lda #0
  sta links+2,x
  sta links+3,x
  ldx pbase
  inx
  stx nlinks
  rts

; 810 에서 A: 네트워크면 기억(→ 811), 再検索이면 다시 찾고 다시 그림. 처리했으면 C = 1
wn_on_a:
  lda sel
  cmp wn_rows
  bcs :+
  clc
  adc wn_top
  sta wn_sel
  clc
  rts
: ldx pidx                 ; 再検索
  stx pidx
  jsr wn_on_go
  jsr load_page
  sec
  rts

; 키 (r, c) 글자 → A
kb_char:
  lda kb_r
  asl
  asl
  clc
  adc kb_r                 ; ×5
  asl                      ; ×10
  clc
  adc kb_c
  tay
  lda kb_sym
  beq :+
  lda kb_symc,y
  rts
: lda kb_low,y
  ldx kb_shift
  beq :+
  cmp #'a'
  bcc :+
  cmp #'z'+1
  bcs :+
  sbc #31                  ; 대문자 (C=0 이므로 -32)
: rts

; 811 그리기: SSID, 비밀번호(마지막 글자만 보임), 키 글자
kb_overlay:
  lda #<asc811
  sta asct
  lda #>asc811
  sta asct+1
  lda #7
  jsr set_color
  ; SSID
  lda #7
  sta tcol
  lda #6
  sta trow
  ldx wn_sel
  WN_PTR
  lda #0
  sta pw
  lda wn_len,x
  cmp #25
  bcc :+
  lda #24
: sta pcnt
: lda pcnt
  beq :+
  ldy pw
  lda (wnp),y
  jsr put_ascii
  inc pw
  dec pcnt
  jmp :-
: ; 비밀번호: 끝 19칸
  lda #12
  sta tcol
  lda #8
  sta trow
  lda kb_len
  sec
  sbc #18
  bcs :+
  lda #0
: sta pw                   ; 보이기 시작할 글자
@pw:
  lda pw
  cmp kb_len
  beq @cur
  clc
  adc #1
  cmp kb_len
  beq :+
  lda #'*'
  bne :++
: ldy pw
  lda kb_text,y
: jsr put_ascii
  inc pw
  jmp @pw
@cur:
  lda #'_'
  jsr put_ascii
  ; 키 글자 4줄 × 10 (칸 왼쪽 열 = 1 + 3c, 줄 = 11 + 3r)
  lda kb_r
  pha
  lda kb_c
  pha
  lda #0
  sta kb_r
@kr:
  lda #0
  sta kb_c
@kc:
  jsr kb_char
  cmp #' '
  beq :+
  pha
  lda kb_c
  asl
  clc
  adc kb_c
  adc #1
  sta tcol
  lda kb_r
  asl
  clc
  adc kb_r
  adc #11
  sta trow
  pla
  jsr put_ascii
: inc kb_c
  lda kb_c
  cmp #10
  bne @kc
  inc kb_r
  lda kb_r
  cmp #4
  bne @kr
  pla
  sta kb_c
  pla
  sta kb_r
  jmp kb_cursor

; 커서(화살표 스프라이트): 키 칸 왼쪽
kb_cursor:
  lda kb_r
  cmp #4
  bne :+
  ; 아래 큰 키: x = 1 + 6c, 줄 23
  lda kb_c
  asl
  clc
  adc kb_c
  asl
  clc
  adc #1
  ldx #23
  jmp :++
: lda kb_c
  asl
  clc
  adc kb_c
  adc #1
  pha
  lda kb_r
  asl
  clc
  adc kb_r
  adc #11
  tax
  pla
: ; A = 열, X = 줄 → 스프라이트(열-1, 줄)
  asl
  asl
  asl
  sec
  sbc #8
  sta oam+3
  txa
  asl
  asl
  asl
  clc
  adc #3
  sta oam
  lda #$FF
  sta oam+1
  lda #0
  sta oam+2
  rts

; 811 버튼
kb_input:
  lda padnew
  and #BTN_UP
  beq :+
  ldx kb_r
  dex
  bpl @rset
  ldx #4
  bne @rset
: lda padnew
  and #BTN_DOWN
  beq @lr
  ldx kb_r
  inx
  cpx #5
  bcc @rset
  ldx #0
@rset:
  stx kb_r
  jmp @clamp
@lr:
  lda padnew
  and #(BTN_LEFT|BTN_RIGHT)
  beq @a
  lda #10
  ldx kb_r
  cpx #4
  bne :+
  lda #5
: sta tmp                  ; 열 수
  lda padnew
  and #BTN_RIGHT
  beq :+
  ldx kb_c
  inx
  cpx tmp
  bcc @cset
  ldx #0
  beq @cset
: ldx kb_c
  dex
  bpl @cset
  ldx tmp
  dex
@cset:
  stx kb_c
@clamp:
  lda kb_r
  cmp #4
  bne :+
  lda kb_c
  cmp #5
  bcc :+
  lda #4
  sta kb_c
: jmp kb_cursor
@a:
  lda padnew
  and #BTN_A
  beq @b
  lda kb_r
  cmp #4
  beq @fn
  jsr kb_char
  cmp #' '
  beq @x
@add:
  ldx kb_len
  cpx #63
  bcs @x
  sta kb_text,x
  inc kb_len
  jmp load_page
@fn:
  lda kb_c
  bne :+
  lda kb_shift             ; Aa
  eor #1
  sta kb_shift
  jmp load_page
: cmp #1
  bne :+
  lda kb_sym               ; 記号
  eor #1
  sta kb_sym
  jmp load_page
: cmp #2
  bne :+
  lda #' '                 ; 空白
  jmp @add
: cmp #3
  beq @del                 ; 削除
  jmp kb_connect           ; 接続
@b:
  lda padnew
  and #BTN_B
  beq @st
  lda kb_len
  bne @del
  ldx #WN_IDX              ; 비어 있으면 810 으로
  stx pidx
  lda #0
  sta sel
  jsr reset_act
  jmp load_page
@del:
  lda kb_len
  beq @x
  dec kb_len
  jmp load_page
@st:
  lda padnew
  and #BTN_START
  beq @x
  jmp kb_connect
@x:
  rts

kb_connect:
  lda #0                   ; START 를 900 으로 넘기지 않게
  sta padnew
  lda kb_len
  beq @x
  FAR wifi_register
  lda #SET_IDX
  sta pidx
  lda #0
  sta sel
  jsr reset_act
  jsr load_page
  lda #1
  sta sync_req             ; 곧 받기(연결 확인)
@x:
  rts


.segment "MODY"
; 810 ↑↓: 쪽(7개 + 「再検索」) 단위. 쪽을 넘을 때만 다시 그림(줄마다 그리면 깜빡여서)
wn_ud:
  lda padnew
  and #BTN_UP
  beq @dn
  lda sel
  beq :+
  dec sel
  jmp cursor_moved
: lda wn_top               ; 첫 줄에서 ↑: 앞 쪽의 마지막 네트워크(첫 쪽이면 마지막 쪽의 再検索)
  bne :++
  jsr wn_last_top
  bne :+
  lda wn_rows              ; 한 쪽뿐: 다시 그리지 않고 再検索 줄로
  sta sel
  jmp cursor_moved
: sta wn_top
  jsr wn_rows_of
  sta sel                  ; 再検索 줄
  jmp @load
: sec
  sbc #7
  sta wn_top
  lda #6
  sta sel
  jmp @load
@dn:
  lda sel
  cmp wn_rows
  bcs :+
  inc sel
  jmp cursor_moved
: lda wn_top               ; 再検索에서 ↓: 다음 쪽 첫 줄(마지막 쪽이면 첫 쪽)
  clc
  adc #7
  cmp wn_n
  bcc :+
  lda #0
: ldx #0
  stx sel
  cmp wn_top
  bne :+
  jmp cursor_moved         ; 한 쪽뿐: 다시 그리지 않음
: sta wn_top
@load:
  lda #1
  sta act
  jmp load_page
wn_last_top:               ; 마지막 쪽 첫 번호 → A
  lda #0
: clc
  adc #7
  cmp wn_n
  bcc :-
  sec
  sbc #7
  rts
wn_rows_of:                ; wn_top 쪽의 줄 수 → A
  lda wn_n
  sec
  sbc wn_top
  cmp #7
  bcc :+
  lda #7
: rts
