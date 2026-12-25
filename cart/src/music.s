; =====================================================================
;  음악 (main.s 에서 .include)  — FamiStudio 사운드 엔진 4.5.5 (MIT, src/snd/LICENSE_FamiStudio.txt)
;   엔진 + 내장 곡은 소리 뱅크 MODS($C000)에. 엔진은 NMI 끝에서 매 프레임(mus_nmi) — 메인이 바빠도(화면 그리기·받기) 박자가 늘어지지 않음.
;   메인에서 곡을 시작·정지하는 동안은 mus_lock 으로 NMI 쪽 엔진을 쉬게 함. 미터(660)는 메인.
;   확장음은 Rainbow 내장 VRC6 호환 음원($41A0~$41A8, FAMISTUDIO_EXP_RAINBOW). 출력은 $41A9 로 켬.
;   내장 곡: 0 = ムサムラのスイング (music/skeleton/musamura_swing.txt → FamiStudio Music Code ca65)
;   알람 차임(alarm.s snd_*)과 같은 2A03 펄스를 쓰므로, 곡을 틀면 차임을 끄고 차임을 울리면 곡을 끈다.
; =====================================================================

FAMISTUDIO_CFG_EXTERNAL     = 1
.define FAMISTUDIO_CA65_ZP_SEGMENT   ZEROPAGE
.define FAMISTUDIO_CA65_RAM_SEGMENT  WRAM
.define FAMISTUDIO_CA65_CODE_SEGMENT MODS
FAMISTUDIO_EXP_RAINBOW      = 1
FAMISTUDIO_CFG_NTSC_SUPPORT = 1
FAMISTUDIO_USE_RELEASE_NOTES = 1
FAMISTUDIO_USE_VOLUME_TRACK = 1
FAMISTUDIO_USE_PITCH_TRACK  = 1
FAMISTUDIO_USE_SLIDE_NOTES  = 1
FAMISTUDIO_USE_VIBRATO      = 1
FAMISTUDIO_USE_ARPEGGIO     = 1
FAMISTUDIO_USE_DUTYCYCLE_EFFECT = 1

.include "snd/famistudio_ca65.s"

.segment "MODS"
.include "snd/musamura_swing.s"

.segment "BSS"
mus_on:   .res 1              ; 1 = 곡 재생 중
mus_song: .res 1
mus_pg:   .res 1              ; 1 = 660 화면(미터 스프라이트 갱신)
mus_t:    .res 3              ; 미터 계산용
mus_fc:   .res 2              ; 재생한 프레임(첫 바퀴 세기)
mus_bgm:  .res 1              ; 1 = 반복부터 리드·에코(2A03 펄스) 끔
mus_lock: .res 1              ; ≠0: 메인이 엔진을 만지는 중 → NMI 는 건너뜀
mus_nb:   .res 1              ; NMI 안에서 엔진이 도는 중(겹침 방지)

.segment "MODS"
mus_init:
  lda #%00000011            ; Rainbow 확장음 출력: EXP6·EXP9 둘 다
  sta $41A9
  lda #$0F
  sta $41AA
  ldx #<music_data_musamura_no_swing
  ldy #>music_data_musamura_no_swing
  lda #1                    ; NTSC
  jmp famistudio_init

; A = 곡 번호
mus_play_m:
  inc mus_lock
  pha
  jsr snd_stop              ; 차임 끄기
  pla
  sta mus_song
  jsr famistudio_music_play
  lda #%00001111            ; 펄스 다시 켜기(반복 구간에서 껐을 수 있음)
  sta $4015
  lda #0                    ; 첫 바퀴는 리드 있음
  sta mus_fc
  sta mus_fc+1
  sta mus_bgm
  lda #1
  sta mus_on
  dec mus_lock
  rts

mus_stop_m:
  inc mus_lock
  lda #0
  sta mus_on
  jsr famistudio_music_stop
  jsr famistudio_update     ; 멈춘 뒤 한 번 더 돌려야 음량 0 이 실제로 써짐(안 그러면 마지막 음이 계속 울림)
  dec mus_lock
  rts

; NMI 에서: 엔진 한 프레임 + 「첫 바퀴만 리드」(12/25 Da.D)
;   ムサムラのスイング 는 28패턴 × 24줄 × 5프레임 = 3360 프레임이 한 바퀴. 그 뒤(반복 구간)는 2A03 펄스 두 개(리드·에코)를 $4015 로 끔
;   (곡을 다시 틀 때 mus_play_m 이 $4015 = $0F 로 되돌림)
MUS_ONCE = 28*24*5
mus_nmi_upd:
  jsr famistudio_update
  lda mus_bgm
  bne @mute
  inc mus_fc
  bne :+
  inc mus_fc+1
: lda mus_fc+1
  cmp #>MUS_ONCE
  bcc @x
  bne :+
  lda mus_fc
  cmp #<MUS_ONCE
  bcc @x
: lda #1
  sta mus_bgm
@mute:
  lda #%00001100            ; APU 펄스 1·2 끔(삼각·노이즈는 그대로). 끈 동안은 엔진이 써도 소리 안 남
  sta $4015
@x:
  rts

mus_frame:                  ; 메인: 660 미터만 (엔진은 NMI)
  lda mus_pg
  beq :+
  jsr mus_meters
: rts

; ---------------------------------------------------------------------
; 660 화면 (load_page 안, 화면 꺼짐): 상태 줄·♪ 표시, 미터 타일 → 스프라이트 CHR 뱅크 1
mus_overlay:
  lda #1
  sta tcol
  lda #4
  sta trow
  lda mus_on
  bne :+
  lda #1                    ; 파랑 「停止中」
  jsr set_color
  lda #<ph660_stop
  ldx #>ph660_stop
  jsr put_phrase
  jmp @list
: lda #6                    ; 노랑 「♪ 곡 이름」
  jsr set_color
  lda #<ph660_s0
  ldx #>ph660_s0
  jsr put_phrase
  lda #7                    ; 목록 줄 앞 ♪ (흰색) — 곡 이름 앞 빈칸(커서 오른쪽, 목업 label 의 첫 글자 자리)
  jsr set_color
  lda links                 ; 링크 0 의 커서 열 + 2
  clc
  adc #2
  sta tcol
  lda links+1
  sta trow
  lda #<ph660_note
  ldx #>ph660_note
  jsr put_phrase
@list:
  ; 미터 타일 + 커서 → 스프라이트 뱅크 1
  lda #1
  sta CHR0_LO
  lda #0
  sta PPUADDR
  sta PPUADDR
  ldx #0
: lda met_tiles,x
  sta PPUDATA
  inx
  cpx #<(MET_NT*16)
  bne :-
  lda #$0F
  sta PPUADDR
  lda #$F0
  sta PPUADDR
  ldx #0
: lda cursor_tile,x
  sta PPUDATA
  inx
  cpx #16
  bne :-
  lda #1
  sta CHR1_LO
  sta mus_pg
  jmp mus_meters

; 미터 7개 × 스프라이트 6개 → oam+4~ (채널 음량 = 볼륨 엔벨로프 값, 음이 없으면 0, 삼각파는 15)
met_x:   .byte 48,72,96,120,152,176,200
met_ch:  .byte 0,1,2,3,5,6,7
met_env: .byte FAMISTUDIO_CH0_ENVS, FAMISTUDIO_CH1_ENVS, FAMISTUDIO_CH2_ENVS, FAMISTUDIO_CH3_ENVS, FAMISTUDIO_VRC6_CH0_ENVS, FAMISTUDIO_VRC6_CH1_ENVS, FAMISTUDIO_VRC6_CH2_ENVS
mus_meters:
  ldx #0
  ldy #4                    ; oam 위치
@ch:
  lda #0
  sta mus_t
  lda mus_on
  beq @lv
  cpx #2                    ; 반복 구간: 리드·에코 미터는 0
  bcs :+
  lda mus_bgm
  bne @lv
: stx mus_t+1
  lda met_ch,x
  tax
  lda famistudio_chn_note,x
  ldx mus_t+1
  cmp #0
  beq @lv
  lda #15
  cpx #2                    ; 삼각파
  beq :+
  stx mus_t+1
  lda met_env,x
  tax
  lda famistudio_env_value,x
  ldx mus_t+1
  and #$0F
: sta mus_t
@lv:
  ; mus_t = 음량 → met_map[v*6 + t]
  lda mus_t
  asl
  sta mus_t+1
  asl
  clc
  adc mus_t+1                ; v*6
  sta mus_t+1
  lda #65                   ; 맨 위 y (66 - 1)
  sta mus_t
@t:
  lda mus_t
  sta oam,y
  stx mus_t+2                 ; x 잠깐
  ldx mus_t+1
  lda met_map,x
  ldx mus_t+2
  sta oam+1,y
  lda #2                    ; 팔레트 2 = 초록(2A03), 3 = 마젠타(VRC6)
  cpx #4
  bcc :+
  lda #3
: sta oam+2,y
  lda met_x,x
  sta oam+3,y
  iny
  iny
  iny
  iny
  inc mus_t+1
  lda mus_t
  clc
  adc #8
  sta mus_t
  cmp #65+48
  bcc @t
  inx
  cpx #7
  beq :+
  jmp @ch
: rts

; 660 에서 A: 재생 / 정지
mus_toggle:
  lda mus_on
  beq :+
  jsr mus_stop_m
  jmp load_page
: lda #0
  jsr mus_play_m
  jmp load_page

.segment "CODE"
; 매 프레임 (메인 루프)
mus_tick:
  lda mus_pg
  beq :+
  FAR mus_frame
: rts

; 코어에서 부르기 쉬운 입구
mus_play:                   ; A = 곡 번호
  FAR mus_play_m
  rts
.segment "MODX"            ; (MODX 에서만 부름, 12/26 코어 정리)
mus_stop:
  lda mus_on
  beq :+
  FAR mus_stop_m
: rts
.segment "CODE"
