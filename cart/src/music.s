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
mus_ext:  .res 1              ; 1 = 받은 곡(데이터는 PRG-RAM 뱅크 SG_RAM 의 $9000(SG_DATA), song.s)

.segment "MODS"
mus_init:
  lda #%00000011            ; Rainbow 확장음 출력: EXP6·EXP9 둘 다
  sta $41A9
  lda #$0F
  sta $41AA
mus_init_b:                 ; 내장곡으로 엔진 준비
  lda #0
  sta mus_ext
  ldx #<music_data_musamura_no_swing
  ldy #>music_data_musamura_no_swing
  lda #1                    ; NTSC
  jmp famistudio_init

; A = 곡 번호
mus_play_m:
  inc mus_lock
  pha
  jsr snd_stop              ; 차임 끄기
  lda mus_ext               ; 받은 곡을 틀고 있었으면 내장곡으로 다시 준비
  beq :+
  jsr mus_stop_e
  jsr mus_init_b
: pla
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
  jsr mus_stop_e
  dec mus_lock
  rts
mus_stop_e:                 ; 엔진 멈춤(받은 곡이면 데이터 뱅크를 잠깐 $8000 에)
  jsr famistudio_music_stop
  lda mus_ext
  beq :+
  jsr mus_map_e
  jsr famistudio_update     ; 멈춘 뒤 한 번 더 돌려야 음량 0 이 실제로 써짐(안 그러면 마지막 음이 계속 울림)
  jmp mus_unmap
: jmp famistudio_update
mus_map_e:
  lda #SG_RAM
  sta PRG8_LO
  lda #$80
  sta PRG8_HI
  rts
mus_unmap:                  ; 메인의 $8000 으로 되돌리기(그림자)
  lda prg_hi
  sta PRG8_HI
  lda prg_lo
  sta PRG8_LO
  rts

; 받은 곡 틀기 (song.s sg_play_x 에서, 데이터 뱅크가 $8000 에 있는 채로). 「첫 바퀴만 리드」는 내장곡만
mus_play_ext:
  inc mus_lock
  jsr snd_stop
  lda #1
  sta mus_ext
  ldx #<SG_DATA
  ldy #>SG_DATA
  lda #1                    ; NTSC
  jsr famistudio_init
  lda #0
  sta mus_song
  jsr famistudio_music_play
  lda #%00001111
  sta $4015
  lda #0
  sta mus_fc
  sta mus_fc+1
  sta mus_bgm
  lda #1
  sta mus_on
  dec mus_lock
  rts

; NMI 에서: 엔진 한 프레임 + 「첫 바퀴만 리드」(12/25 Da.D)
;   ムサムラのスイング 는 28패턴 × 24줄 × 5프레임 = 3360 프레임이 한 바퀴. 그 뒤(반복 구간)는 2A03 펄스 두 개(리드·에코)를 $4015 로 끔
;   (곡을 다시 틀 때 mus_play_m 이 $4015 = $0F 로 되돌림)
MUS_ONCE = 28*24*5
mus_nmi_upd:
  lda mus_ext               ; 받은 곡: 데이터 뱅크를 $8000 에 놓고 한 프레임, 끝나면 메인 뱅크로
  beq :+
  jsr mus_map_e
  jsr famistudio_update
  jmp mus_unmap
: jsr famistudio_update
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
  FAR sg_660                ; 장착한 곡 줄·new·곡 수·알림 줄 (song.s)
  lda #$3F                  ; 스프라이트 팔레트 2·3 의 2번 색 = 파랑(꺼진 미터의 맨 아래 칸)
  sta PPUADDR
  lda #$1A
  sta PPUADDR
  lda #$12
  sta PPUDATA
  lda #$3F
  sta PPUADDR
  lda #$1E
  sta PPUADDR
  lda #$12
  sta PPUDATA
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

; 미터 7개 × 스프라이트 8개 → oam+4~ (12/26 뮤직박스: 4px 눈금 16칸, y 64~126) (채널 음량 = 볼륨 엔벨로프 값, 음이 없으면 0, 삼각파는 15)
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
  ; mus_t = 음량 → met_map[v*8 + t]
  lda mus_t
  asl
  asl
  asl
  sta mus_t+1               ; v*8
  lda #63                   ; 맨 위 y (64 - 1)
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
  cmp #63+64
  bcc @t
  inx
  cpx #7
  beq :+
  jmp @ch
: rts

; 660 에서 A: 재생 / 정지
mus_toggle:                 ; 2P A: 장착한 곡 재생/정지 (660·661 이면 화면도)
  lda mus_on
  beq :+
  jsr mus_stop_m
  jmp @rd
: FAR mb_play               ; (song.s) 장착한 곡이 없으면 아무것도
@rd:
  lda mode900
  bne @x
  lda pidx
  cmp #MUS_IDX
  beq :+
  cmp #SL_IDX
  bne @x
: jmp load_page
@x:
  rts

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
