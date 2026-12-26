; =====================================================================
;  750 アラーム・時報 + 알람이 울릴 때 화면(759) + 소리  (main.s 에서 .include)
;   - 750: アラーム ON/OFF, 時刻(←→ 10분씩), 時報 ON/OFF, 音(지금은 チャイム 만), テスト(A)
;   - 정한 시각이 되면 759 화면 + 차임 반복. A 끄기, B 5분 뒤 다시
;   - 時報: 켜 두면 900 待受画面에서 매시 정각에 「삐 삐 삐 삐-」
;   - 설정은 ESP 파일 22 (region.s 의 rg_save) 에 함께 저장
;   - 751 おやすみ通知 / 758 おやすみ 화면 (oyasumi.s). 우선순위 アラーム > おやすみ > 時報
; =====================================================================

G_N = 58
G_COLON = 59
SND_REST = $FF

.segment "ZEROPAGE"
tmp2:     .res 2
snd_p:    .res 2

.segment "BSS"
al_on:    .res 1
al_h:     .res 1
al_m:     .res 1
al_jiho:  .res 1
al_snd:   .res 1           ; 알람 소리: 0 차임, 1 = 내장 곡 0 (ムサムラのスイング)
al_req:   .res 1           ; 1 = 울려야 함(main 루프가 처리)
al_snooze:.res 1           ; 남은 분(0 = 없음)
al_prev:  .res 1           ; 울리기 전 페이지
al_psel:  .res 1           ; 그때 커서
al_pact:  .res 1
al_test:  .res 1
al_pmus:  .res 1           ; 울리기 전에 곡이 나오고 있었음           ; 1 = 750 テスト(「5分後」 없음)
al_was900:.res 1
snd_mode: .res 1           ; 0 없음, 1 알람, 2 시보, 3 おやすみ (모두 한 번)
oy_on:    .res 1           ; おやすみ通知
oy_h:     .res 1
oy_m:     .res 1
oy_req:   .res 1           ; 1 = 띄워야 함(알람이 울리는 중이면 기다림)
oy_snooze:.res 1           ; B 「30分後」 남은 분
oy_tmo:   .res 1           ; 화면이 떠 있는 분(5 → 저절로 닫기)
oy_close: .res 1
oy_test:  .res 1
oy_prev:  .res 1
oy_psel:  .res 1
oy_pact:  .res 1
oy_was900:.res 1
oy_pmus:  .res 1
al_hit:   .res 1           ; 이번 분에 알람·おやすみ 가 울림 → 時報 건너뜀
jh_req:   .res 1           ; 時報 화면 띄우기
jh_t:     .res 1           ; 時報 화면 남은 프레임
jh_pmus:  .res 1           ; 時報 전에 나오던 곡(mus_code), 닫을 때 다시
alm_bb:   .res 2           ; 750 큰 시각 첫 타일(꺼짐 파랑)
alm_bc:   .res 2           ; (켜짐 하늘)
snd_t:    .res 1
sv_h:     .res 1
sv_m:     .res 1
sv_s:     .res 1

.segment "MODX"            ; (12/25 코어 자리: 차임 소리·시작·진행은 MODX, 끄기(snd_stop)만 코어)
; [주기 아래, 주기 위(또는 SND_REST), 프레임] … [0,0,0] 끝
snd_alarm: .byte 112,0,6, 0,SND_REST,3, 142,0,6, 0,SND_REST,3, 112,0,6, 0,SND_REST,3, 142,0,6, 0,SND_REST,9, 94,0,21, 0,SND_REST,36, 0,0,0
snd_jiho:  .byte 253,0,7, 0,SND_REST,53, 253,0,7, 0,SND_REST,53, 253,0,7, 0,SND_REST,53, 126,0,72, 0,0,0
snd_oya:   .byte 142,0,14, 0,SND_REST,6, 169,0,14, 0,SND_REST,6, 213,0,48, 0,0,0   ; ソ ミ ド (부드럽게 한 번)

; ---------------------------------------------------------------------
; 소리
snd_start:                 ; A = 1 알람 / 2 시보
  pha
  jsr mus_stop             ; 곡이 울리고 있으면 끔
  pla
  sta snd_mode
  lda #$01
  sta $4015
  lda #$08
  sta $4001
  lda snd_mode
  cmp #1
  bne :+
  lda #<snd_alarm
  ldx #>snd_alarm
  bne :+++
: cmp #3
  bne :+
  lda #<snd_oya
  ldx #>snd_oya
  bne :++
: lda #<snd_jiho
  ldx #>snd_jiho
: sta snd_p
  stx snd_p+1
  lda #1
  sta snd_t
  rts
.segment "CODE"
snd_stop:
  lda #0
  sta snd_mode
  lda #$B0
  sta $4000
  rts
.segment "MODX"
snd_tick:
  lda snd_mode
  bne :+
  rts
: dec snd_t
  beq :+
  rts
: ldy #2
  lda (snd_p),y
  bne @note
  ; 끝: 알람 차임도 시보도 한 번만(12/25 Da.D). 곡으로 울릴 때는 곡의 반복 설정대로
  jmp snd_stop
@note:
  sta snd_t
  ldy #1
  lda (snd_p),y
  cmp #SND_REST
  bne :+
  lda #$B0                 ; 소리 0
  sta $4000
  jmp @adv
: lda #$B8                 ; 50%, 길이 멈춤, 크기 8
  sta $4000
  ldy #0
  lda (snd_p),y
  sta $4002
  iny
  lda (snd_p),y
  sta $4003
@adv:
  clc
  lda snd_p
  adc #3
  sta snd_p
  bcc :+
  inc snd_p+1
: rts

; ---------------------------------------------------------------------
; tick_clock 이 매분(초 = 0) — FAR (코어 자리가 모자라 MODX)
.segment "MODX"
al_minute:
  lda #0
  sta al_hit
  lda clock_ok             ; 시각을 아직 못 맞췄으면(SNTP 전 임시 시각) 알람·おやすみ·時報 모두 쉼 (12/26 점검)
  bne :+
  rts
:
  ; アラーム: 5분 뒤 다시 / 정한 시각
  lda al_snooze
  beq :+
  dec al_snooze
  bne :+
  inc al_req
  inc al_hit
: lda al_on
  beq :+
  lda hour
  cmp al_h
  bne :+
  lda min
  cmp al_m
  bne :+
  inc al_req
  inc al_hit
: ; おやすみ: 30분 뒤 다시 / 정한 시각
  lda oy_snooze
  beq :+
  dec oy_snooze
  bne :+
  inc oy_req
  inc al_hit
: lda oy_on
  beq :+
  lda hour
  cmp oy_h
  bne :+
  lda min
  cmp oy_m
  bne :+
  inc oy_req
  inc al_hit
: ; おやすみ 화면이 5분 떠 있으면 저절로 닫기
  lda mode900
  bne :+
  lda pidx
  cmp #OYA_IDX
  bne :+
  inc oy_tmo
  lda oy_tmo
  cmp #5
  bcc :+
  inc oy_close
: ; 時報: 900 에서 정각, 이번 분에 다른 알림이 없을 때만
  lda al_hit
  bne :+
  lda min
  bne :+
  lda al_jiho
  beq :+
  lda mode900
  beq :+
  inc jh_req               ; 時報 화면(757)을 6초 (목업과 같음)
: rts

.segment "MODX"            ; (12/25 코어 자리: 울리기·끄기도 MODX, main 은 FAR al_check)
; main 루프: 울리기
al_check:
  lda oy_close             ; おやすみ 화면 5분 → 900
  beq :+
  lda #0
  sta oy_close
  lda mode900              ; (900 에서는 pidx 가 남아 있으므로 함께 확인)
  bne :+
  lda pidx
  cmp #OYA_IDX
  bne :+
  FAR oy_timeout
  rts
: lda al_req
  bne @al
  lda oy_req               ; おやすみ: 알람이 울리는 중이면 끈 뒤에
  beq @x
  ldx mode900
  bne @oy
  lda pidx
  cmp #RING_IDX
  beq @x
@oy:
  lda #0
  sta oy_req
  sta oy_test
  FAR oy_fire
@x:
  lda jh_req               ; 時報: 900 에 있을 때만
  beq :+
  lda #0
  sta jh_req
  lda mode900
  beq :+
  FAR jh_fire
: lda mode900              ; 時報 화면 6초 뒤 900
  bne :+
  lda pidx
  cmp #JH_IDX
  bne :+
  lda frames               ; 2프레임에 1씩
  lsr
  bcc :+
  dec jh_t
  bne :+
  FAR jh_close
: rts
@al:
  lda #0
  sta al_req
  sta al_test
al_fire:
  lda pidx
  ldx mode900              ; 900 이면 pidx 가 지난 화면 그대로라 「울리는 중」 아님
  bne :+
  cmp #RING_IDX
  beq @snd                 ; 이미 울리는 중
:
  sta al_prev
  jsr mus_code             ; 울리기 전에 곡이 나오고 있었으면 끈 뒤 다시 틀기(받은 곡 포함, song.s)
  sta al_pmus
  lda sel
  sta al_psel
  lda act
  sta al_pact
  lda mode900
  sta al_was900
  beq :+
  jsr idle_leave
: lda #RING_IDX
  sta pidx
  lda #0
  sta sel
  jsr reset_act
  jsr load_page
@snd:
  lda al_snd
  beq :+
  lda #0                   ; 곡으로 울리기 (A부터 반복)
  jmp mus_play
: lda #1
  jmp snd_start

; 759 화면의 버튼: A 끄기, B 5분 뒤
ring_input:
  lda padnew
  and #(BTN_A|BTN_B)
  bne :+
  rts
: and #BTN_B
  beq :+
  lda al_test
  bne :+
  lda #5
  sta al_snooze
: jsr snd_stop
  jsr mus_stop
  lda al_pmus              ; 울리기 전에 듣던 곡 다시
  beq :+
  pha
  lda #0
  sta al_pmus
  pla
  jsr mus_resume
: lda al_was900
  beq :+
  jmp enter_900
: lda al_prev              ; 울리기 전 페이지·커서 그대로
  sta pidx
  lda al_psel
  sta sel
  lda al_pact
  sta act
  jmp load_page

; 750 ←→ (sel 0 ON/OFF, 1 시각, 2 시보). A 는 sel 4 테스트
.segment "MODX"                ; (12/25: MODP 자리가 모자라 750 그리기·←→ 를 MODX 로)
alm_lr:
  lda sel
  bne :+
  lda al_on
  eor #1
  sta al_on
  jmp @save
: cmp #2
  bne :+
  lda al_jiho
  eor #1
  sta al_jiho
  jmp @save
: cmp #3                   ; 音: 차임 ↔ 곡
  bne :+
  lda al_snd
  eor #1
  sta al_snd
  jmp @save
: cmp #1
  beq :+
  rts
: ; 10분씩
  lda padnew
  and #BTN_RIGHT
  beq @minus
  lda al_m
  clc
  adc #10
  cmp #60
  bcc :+
  sbc #60
  inc al_h
: sta al_m
  lda al_h
  cmp #24
  bcc @save
  lda #0
  sta al_h
  jmp @save
@minus:
  lda al_m
  sec
  sbc #10
  bcs :+
  adc #60
  dec al_h
  bpl :+
  pha
  lda #23
  sta al_h
  pla
: sta al_m
@save:
  lda #120                 ; 2초 뒤 저장
  sta sv_due
  ; 바뀐 칸만 (0 말풍선, 1 ON/OFF, 2 시각, 3 時報, 4 音, 5 おやすみ)
  lda sel
  cmp #2
  bne :+
  ldx #3
  jmp alm_cell
: cmp #3
  bne :+
  ldx #4
  jmp alm_cell
: pha
  jsr alm_bigupd           ; ON/OFF·시각: 큰 시각(색·숫자)
  ldx #0
  jsr alm_cell             ; 말풍선
  pla
  tax
  inx                      ; sel 0 → 칸 1, sel 1 → 칸 2
  jmp alm_cell

; 칸 X 다시 그리기 (화면 그대로)
alm_cell:
  txa
  pha
  jsr vc_begin
  pla
  jsr alm_val
  jmp vc_end

; ---------------------------------------------------------------------
; 큰 시각(목업 bigText = 900 과 같은 테두리)을 지금 페이지에: hh:mm = al_h, al_m, 위치 (11, 6)
alm_big:
  jsr alm_clk
  jmp alm_big2
alm_clk:
  ; build_clock 은 hour·min·secs 를 쓰므로 잠깐 바꿔 씀(콜론은 늘 보임)
  lda hour
  sta sv_h
  lda min
  sta sv_m
  lda secs
  sta sv_s
  lda al_h
  sta hour
  lda al_m
  sta min
  lda #0
  sta secs
  jsr build_clock
  lda sv_h
  sta hour
  lda sv_m
  sta min
  lda sv_s
  sta secs
  rts
alm_big2:
  ; 큰 시계 타일을 두 벌(꺼짐 파랑 alm_bb, 켜짐 하늘 alm_bc) 올림 — ON/OFF 는 네임테이블만 바꾸면 됨
  lda #1
  jsr set_color
  lda dyn
  sta alm_bb
  lda dyn+1
  sta alm_bb+1
  jsr @up
  lda #5
  jsr set_color
  lda dyn
  sta alm_bc
  lda dyn+1
  sta alm_bc+1
  jsr @up
  jsr alm_bsel             ; pp = 지금 색의 첫 타일, 색
  ; 네임테이블·확장 속성 (5줄 × 17)
  lda #5
  sta trow
  ldx #0
@r:
  lda #11
  sta tcol
  ldy #17
@c:
  txa
  pha
  tya
  pha
  lda clkbuf,x
  sec
  sbc #T_BIG
  clc
  adc pp
  sta tmp2
  lda pp+1
  adc #0
  sta tmp2+1
  jsr nt_put_t
  inc tcol
  pla
  tay
  pla
  tax
  inx
  dey
  bne @c
  inc trow
  cpx #85
  bne @r
  rts
@up:
  lda #<big_tiles
  sta gp
  lda #>big_tiles
  sta gp+1
  ldx #BIG_N
: txa
  pha
  lda gp
  sta src
  lda gp+1
  sta src+1
  jsr up_tile
  inc dyn
  bne :+
  inc dyn+1
: clc
  lda gp
  adc #8
  sta gp
  bcc :+
  inc gp+1
: pla
  tax
  dex
  bne :---
  rts

; 지금 색: 켜짐 하늘(alm_bc), 꺼짐 파랑(alm_bb) → pp, set_color
alm_bsel:
  lda al_on
  beq :+
  lda alm_bc
  sta pp
  lda alm_bc+1
  sta pp+1
  lda #5
  jmp set_color
: lda alm_bb
  sta pp
  lda alm_bb+1
  sta pp+1
  lda #1
  jmp set_color

; nt_put 과 같지만 타일 번호 = tmp2 (16비트)
nt_put_t:
  lda dyn
  pha
  lda dyn+1
  pha
  lda tmp2
  sta dyn
  lda tmp2+1
  sta dyn+1
  jsr nt_put
  pla
  sta dyn+1
  pla
  sta dyn
  rts

; 오른쪽 값 「ON」/「OFF」 → tbuf
tb_onoff:
  ldx #0
  cmp #0
  beq :+
  lda #56
  jsr tb_put
  lda #G_N
  jsr tb_put
  jmp tb_end
: lda #56
  jsr tb_put
  lda #57
  jsr tb_put
  lda #57
  jsr tb_put
  jmp tb_end

; 750 그리기 (load_page 안, 750 ROM 뱅크가 $8000)
alm_overlay:
  jsr alm_big
  jsr vc_reset
  ldx #0
@s:
  lda alm_sc0,x            ; 칸 깔기
  sta tcol
  lda alm_srow,x
  sta trow
  txa
  pha
  lda alm_sn,x
  jsr vc_rsv
  jsr vc_begin
  pla
  pha
  jsr alm_val
  jsr vc_end_now
  pla
  tax
  inx
  cpx #6
  bne @s
  rts
; 칸: 0 말풍선, 1 アラーム, 2 時刻, 3 時報, 4 音, 5 おやすみ
alm_sc0:  .byte 9, 27, 25, 27, 12, 25
alm_srow: .byte 11, 14, 16, 18, 20, 24
alm_sn:   .byte 22, 3, 5, 3, 18, 5

; 칸 A 의 내용 (vc_begin 뒤, tcol·trow 는 칸 자리)
alm_val:
  cmp #0
  beq @bub
  cmp #2
  bne :+
  jmp @tm
: cmp #3
  bne :+
  jmp @jh
: cmp #4
  bne :+
  jmp @snd
: cmp #5
  bne :+
  jmp @oya
: ; 1: アラーム ON/OFF (하늘)
  lda #5
  jsr set_color
  lda al_on
  jsr tb_onoff
  lda #30
  jmp put_tbuf_right
@bub:                      ; 말풍선 (노랑)
  lda #6
  jsr set_color
  lda act
  bne :+
  lda #<ph750_0
  ldx #>ph750_0
  jmp put_phrase
: lda al_on
  bne :+
  lda #<ph750_1
  ldx #>ph750_1
  jmp put_phrase
: ldx #0
  lda al_h
  clc
  jsr tb_num
  lda al_m
  bne :+
  jsr tb_end
  jsr put_tbuf
  lda #<ph750_2            ; 「時に起こすね！」
  ldx #>ph750_2
  jmp put_phrase
: lda #G_JI
  jsr tb_put
  lda al_m
  sec
  jsr tb_num
  jsr tb_end
  jsr put_tbuf
  lda #<ph750_3            ; 「分に起こすね！」
  ldx #>ph750_3
  jmp put_phrase
@tm:
  lda #5
  jsr set_color
  ldx #0
  lda al_h
  sec
  jsr tb_num
  lda #G_COLON
  jsr tb_put
  lda al_m
  sec
  jsr tb_num
  jsr tb_end
  lda #30
  jmp put_tbuf_right
@jh:
  lda #5
  jsr set_color
  lda al_jiho
  jsr tb_onoff
  lda #30
  jmp put_tbuf_right
@snd:                      ; 「チャイム」 / 곡 이름 (오른쪽 맞춤)
  lda #5
  jsr set_color
  lda al_snd
  bne :+
  lda #30
  sec
  sbc ph750_4              ; 첫 바이트 = 칸 수
  sta tcol
  lda #<ph750_4
  ldx #>ph750_4
  jmp put_phrase
: lda #30
  sec
  sbc ph750_5
  sta tcol
  lda #<ph750_5
  ldx #>ph750_5
  jmp put_phrase
@oya:                      ; おやすみ: 시각 / OFF
  lda #5
  jsr set_color
  lda oy_on
  beq :+
  ldx #0
  lda oy_h
  sec
  jsr tb_num
  lda #G_COLON
  jsr tb_put
  lda oy_m
  sec
  jsr tb_num
  jsr tb_end
  jmp :++
: jsr tb_onoff
: lda #30
  jmp put_tbuf_right

; ←→ 뒤 큰 시각: 숫자(네임테이블 → NMI nq)·색(확장 속성 → 바로)
alm_bigupd:
  jsr alm_clk              ; clkbuf
  jsr alm_bsel             ; pp = 타일 벌, tpal = 색
  ldx #0                   ; clkbuf 위치
  ldy #0                   ; nq_buf 위치 (줄마다 [주소 위, 아래, 타일 17, 확장 속성 17])
  lda #5
  sta trow
@r:
  lda trow                 ; $2000 + trow*32 + 11
  lsr
  lsr
  lsr
  ora #$20
  sta nq_buf,y
  lda trow
  asl
  asl
  asl
  asl
  asl
  ora #11
  sta nq_buf+1,y
  iny
  iny
  lda #17
  sta pcnt
@c:
  lda clkbuf,x
  sec
  sbc #T_BIG
  clc
  adc pp
  sta nq_buf,y
  lda pp+1
  adc #0
  clc
  adc #4
  ora tpal
  sta nq_buf+17,y
  iny
  inx
  dec pcnt
  bne @c
  tya
  clc
  adc #17
  tay
  inc trow
  lda trow
  cmp #10
  bne @r
  lda #0
  sta nq_i
  lda #5
  sta nq_n
  rts

; 759 그리기: 「7時30分です！」 (노랑)
ring_overlay:
  lda #6
  jsr set_color
  lda #9
  sta tcol
  lda #6
  sta trow
  ldx #0
  lda hour
  clc
  jsr tb_num
  lda #G_JI
  jsr tb_put
  lda min
  sec
  jsr tb_num
  jsr tb_end
  jsr put_tbuf
  lda #<ph759_0
  ldx #>ph759_0
  jsr put_phrase
  ; 오늘 쓰레기·날씨·우산 (목업 alarmPage 와 같은 순서, 12행부터)
  lda #9
  sta tcol
  lda #12
  sta trow
  FAR gb_ring_line
  bcc :+
  inc trow
  inc trow
: lda #9
  sta tcol
  FAR wx_ring_line
  cmp #50
  bcc @nou
  cmp #101
  bcs @nou
  inc trow
  inc trow
  lda #9
  sta tcol
  lda #5
  jsr set_color
  lda #<ph759_6            ; 「傘を忘れずにね」
  ldx #>ph759_6
  jsr put_phrase
@nou:
  ; 안내(초록): 진짜 알람 「Aで止める　Bで5分後」 / テスト 「ボタンで止める」
  lda #4
  jsr set_color
  lda #1
  sta tcol
  lda #24
  sta trow
  lda al_test
  bne :+
  lda #<ph759_1
  ldx #>ph759_1
  jmp put_phrase
: lda #<ph759_2
  ldx #>ph759_2
  jmp put_phrase
