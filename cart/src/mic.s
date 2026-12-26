; ---------------------------------------------------------------------
; 2P 마이크 톡톡(12/27 Da.D): 900 에서 컨트롤러 마이크를 두 번 톡톡 → 700 伝言板을 5초 보여 주고 900 으로
;  버튼을 누르면 700 에 머묾(그 뒤는 보통 대기 시간대로). 끄려면 컨트롤러 마이크 볼륨을 내림(설정 없음)
;  마이크 = $4016 bit 2(큰 소리일 때 1). wait_nmi 가 기다리는 동안 계속 읽어 mic_acc 에 모음
;  톡 = 큰 소리 1~MIC_TAP 프레임, 두 톡 사이 조용함 MIC_G0~MIC_G1 프레임. 길게 이어지는 소리(말·TV)는 버림
MIC_TAP = 6                ; 0.1초
MIC_G0  = 4                ; 두 톡 사이 0.07~0.5초
MIC_G1  = 30
MIC_PEEK = 300             ; 5초
.segment "WRAM"
mic_acc:  .res 1           ; 이번 프레임에 큰 소리가 있었으면 bit 2
mic_run:  .res 1           ; 큰 소리 이어진 프레임
mic_gap:  .res 1           ; 톡 뒤 조용한 프레임
mic_tc:   .res 1           ; 1 = 톡 하나 들음
mic_pk:   .res 2           ; 700 보여 주는 남은 프레임
.segment "MODY"
mic_tick:
  lda mic_acc
  ldx #0
  stx mic_acc
  ldx mode900
  bne @in900
  ; 900 밖: 톡톡으로 들어온 700 이면 5초 뒤 900 (버튼을 누르면 그만)
  lda #0
  sta mic_tc
  lda mic_pk
  ora mic_pk+1
  beq @x
  lda padnew
  ora padnew2
  bne @stop
  lda pidx
  cmp #BD_IDX
  bne @stop
  lda mic_pk
  bne :+
  dec mic_pk+1
: dec mic_pk
  lda mic_pk
  ora mic_pk+1
  bne @x
  jmp enter_900
@stop:
  lda #0
  sta mic_pk
  sta mic_pk+1
@x:
  rts
@in900:
  and #4
  beq @quiet
  inc mic_run              ; 큰 소리
  lda mic_run
  cmp #MIC_TAP+1
  bcc @rt
  lda #MIC_TAP+1           ; 길게 이어짐 → 톡 아님
  sta mic_run
  lda #0
  sta mic_tc
  rts
@quiet:
  lda mic_run
  beq @gap
  ldx #0                   ; 큰 소리가 방금 끝남
  stx mic_run
  cmp #MIC_TAP+1
  bcs @reset               ; 너무 길었음
  lda mic_tc
  beq @first
  lda mic_gap
  cmp #MIC_G0
  bcc @first               ; 너무 붙음(울림) → 이것을 첫 톡으로
  ; 두 번째 톡 → 700
  lda #0
  sta mic_tc
  lda #<MIC_PEEK
  sta mic_pk
  lda #>MIC_PEEK
  sta mic_pk+1
  jsr idle_leave
  lda #<700
  sta tmp
  lda #>700
  sta tmp+1
  FAR num_go
  lda #0
  sta padnew
  sta padnew2
  rts
@first:
  lda #1
  sta mic_tc
  lda #0
  sta mic_gap
  rts
@gap:
  lda mic_tc
  beq @rt
  inc mic_gap
  lda mic_gap
  cmp #MIC_G1+1
  bcc @rt
@reset:
  lda #0
  sta mic_tc
@rt:
  rts
