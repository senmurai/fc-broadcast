; =====================================================================
;  おやすみ通知  (main.s 에서 .include, 코드는 MODX)
;   - 751 설정: おやすみ通知 ON/OFF, お知らせ時刻(←→ 30분씩), テスト(A)
;   - 정한 시각이 되면 758 화면 + 부드러운 차임 한 번. A 닫기, B 30분 뒤 다시
;   - 우선순위 アラーム > おやすみ > 時報 (alarm.s 의 al_minute·al_check)
;       おやすみ 화면 중 アラーム → 알람이 가져가고, 끄면 おやすみ 화면으로 돌아옴
;       アラーム 이 울리는 중 → 끈 뒤에 おやすみ
;   - 5분 동안 아무도 안 누르면 저절로 닫고 900 (밤새 화면이 멈춰 있지 않게)
;   - 설정은 ESP 파일 22 (region.s rg_save, 49~51바이트)
; =====================================================================

.segment "MODX"

; 정한 시각(또는 30분 뒤): 758 화면 띄우기
oy_fire:
  lda pidx
  ldx mode900
  bne :+
  cmp #OYA_IDX
  beq @snd
:
  sta oy_prev
  jsr mus_code             ; 듣던 곡은 닫을 때 다시
  sta oy_pmus
  lda sel
  sta oy_psel
  lda act
  sta oy_pact
  lda mode900
  sta oy_was900
  beq :+
  jsr idle_leave
: lda #OYA_IDX
  sta pidx
  lda #0
  sta sel
  jsr reset_act
  jsr load_page
@snd:
  lda #0
  sta oy_tmo
  sta idle_s
  sta idle_s+1
  lda #3
  jmp snd_start

; 758 화면의 버튼: A 닫기, B 30분 뒤 (テスト 때는 어느 쪽이든 닫기)
oy_input:
  lda padnew
  and #(BTN_A|BTN_B)
  bne :+
  rts
: and #BTN_B
  beq :+
  lda oy_test
  bne :+
  lda #30
  sta oy_snooze
: jsr snd_stop
  lda #0
  sta idle_s
  sta idle_s+1
  lda oy_pmus
  beq :+
  pha
  lda #0
  sta oy_pmus
  pla
  jsr mus_resume
: lda oy_was900
  beq :+
  jmp enter_900
: lda oy_prev              ; 띄우기 전 페이지·커서 그대로
  sta pidx
  lda oy_psel
  sta sel
  lda oy_pact
  sta act
  jmp load_page

; 5분 동안 그대로 → 900 (곡은 다시 틀지 않음: 잠들었을 수도 있으니)
oy_timeout:
  jsr snd_stop
  lda #0
  sta oy_pmus
  jmp enter_900

; 751 ←→ / A (sel 0 ON/OFF, 1 시각 30분씩, 2 テスト)
oy_lr:
  lda sel
  bne :+
  lda oy_on
  eor #1
  sta oy_on
  jmp @save
: cmp #1
  beq :+
  rts
: lda padnew
  and #BTN_LEFT
  bne @minus
  lda oy_m
  clc
  adc #30
  cmp #60
  bcc :+
  sbc #60
  inc oy_h
: sta oy_m
  lda oy_h
  cmp #24
  bcc @save
  lda #0
  sta oy_h
  beq @save
@minus:
  lda oy_m
  sec
  sbc #30
  bcs :+
  adc #60
  dec oy_h
  bpl :+
  pha
  lda #23
  sta oy_h
  pla
: sta oy_m
@save:
  lda #120                 ; 2초 뒤 저장
  sta sv_due
  lda sel                  ; 말풍선 + 바뀐 줄만 (sel 0 → 칸 1, sel 1 → 칸 2)
  pha
  ldx #0
  jsr oy_cell
  pla
  tax
  inx
oy_cell:
  txa
  pha
  jsr vc_begin
  pla
  jsr oy_val
  jmp vc_end

oy_a:
  lda sel
  cmp #2
  beq :+
  cmp #1                   ; 時刻 줄은 A 로 안 바뀜(750 과 같음)
  beq @x
  jmp oy_lr
: lda #1
  sta oy_test
  jmp oy_fire
@x:
  rts

; 「ON」/「OFF」 → tbuf
oy_onoff:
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

; hh:mm → tbuf
oy_hhmm:
  ldx #0
  lda oy_h
  sec
  jsr tb_num
  lda #G_COLON
  jsr tb_put
  lda oy_m
  sec
  jsr tb_num
  jmp tb_end

; 751 그리기 (load_page 안, 751 ROM 뱅크가 $8000): 칸 0 말풍선, 1 ON/OFF, 2 시각 + 알람 주의
oye_overlay:
  jsr vc_reset
  ldx #0
@s:
  lda oy_sc0,x
  sta tcol
  lda oy_srow,x
  sta trow
  txa
  pha
  lda oy_sn,x
  jsr vc_rsv
  jsr vc_begin
  pla
  pha
  jsr oy_val
  jsr vc_end_now
  pla
  tax
  inx
  cpx #3
  bne @s
  ; 알람이 켜져 있으면 「※オフ中はアラームも鳴りません」 (빨강)
  lda al_on
  beq @x
  lda #2
  jsr set_color
  lda #1
  sta tcol
  lda #24
  sta trow
  lda #<ph751_3
  ldx #>ph751_3
  jmp put_phrase
@x:
  rts
oy_sc0:  .byte 9, 27, 25
oy_srow: .byte 13, 16, 18
oy_sn:   .byte 22, 3, 5

; 칸 A 의 내용
oy_val:
  cmp #1
  bne :+
  lda #5                   ; ON/OFF (하늘)
  jsr set_color
  lda oy_on
  jsr oy_onoff
  lda #30
  jmp put_tbuf_right
: cmp #2
  bne :+
  lda #5
  jsr set_color
  jsr oy_hhmm
  lda #30
  jmp put_tbuf_right
: ; 0: 말풍선 (노랑) 「23時に声をかけるね」 / 「23時半に声をかけるね」 / 「おやすみ通知はオフだよ」
  lda #6
  jsr set_color
  lda oy_on
  bne :+
  lda #<ph751_2
  ldx #>ph751_2
  jmp put_phrase
: ldx #0
  lda oy_h
  clc
  jsr tb_num
  jsr tb_end
  jsr put_tbuf
  lda oy_m
  bne :+
  lda #<ph751_0
  ldx #>ph751_0
  jmp put_phrase
: lda #<ph751_1            ; 30분: 「時半に…」
  ldx #>ph751_1
  jmp put_phrase

; 758 그리기: 알람이 켜져 있으면 주의 2줄, 24행 안내
oya_overlay:
  lda #0
  sta oy_tmo
  lda al_on
  beq :+
  lda #2
  jsr set_color
  lda #9
  sta tcol
  lda #18
  sta trow
  lda #<ph758_0
  ldx #>ph758_0
  jsr put_phrase
  lda #9
  sta tcol
  lda #20
  sta trow
  lda #<ph758_1
  ldx #>ph758_1
  jsr put_phrase
: lda #4
  jsr set_color
  lda #1
  sta tcol
  lda #24
  sta trow
  lda oy_test
  bne :+
  lda #<ph758_2
  ldx #>ph758_2
  jmp put_phrase
: lda #<ph758_3
  ldx #>ph758_3
  jmp put_phrase

; ---------------------------------------------------------------------
; 時報 화면(757): 900 에서 정각에 6초. 버튼이나 6초 뒤 900 으로 (목업 fireAlarm('jiho'))
jh_fire:
  jsr mus_code             ; 듣던 곡(받은 곡 포함)은 닫을 때 다시 (12/26 Da.D)
  sta jh_pmus
  jsr idle_leave
  lda #JH_IDX
  sta pidx
  lda #0
  sta sel
  jsr reset_act
  jsr load_page
  lda #180                 ; 2프레임에 1씩 줄어 6초
  sta jh_t
  lda #2
  jmp snd_start
jh_input:
  lda padnew
  ora padnew2
  bne jh_close
  rts
jh_close:
  jsr snd_stop
  lda jh_pmus              ; 時報 전에 듣던 곡 다시
  beq :+
  pha
  lda #0
  sta jh_pmus
  pla
  jsr mus_resume
: jmp enter_900

; 757 그리기: 「7時をお知らせします」(노랑), 날씨 줄, 화면 조정 그림 속 「07:00」(흰)
jh_overlay:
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
  jsr tb_end
  jsr put_tbuf
  lda #<ph757_0
  ldx #>ph757_0
  jsr put_phrase
  lda #9
  sta tcol
  sta trow
  FAR wx_ring_line
  lda #7
  jsr set_color
  lda #17
  sta tcol
  lda #16
  sta trow
  ldx #0
  lda hour
  sec
  jsr tb_num
  jsr tb_end
  jsr put_tbuf
  lda #<ph757_1
  ldx #>ph757_1
  jmp put_phrase
