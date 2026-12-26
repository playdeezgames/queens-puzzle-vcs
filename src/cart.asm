; Queen's Puzzle for the VCS: eight queens on a chessboard, none able to take another. 4K and no extra RAM.
;
; The board is 32 playfield blocks wide, four to a square, and 8 rows of 21 lines. A square some queen can reach has the
; middle of its check turned inside out, so checks and marks share one colour. No two queens are ever in one row, so
; player 0 is all of them: it is moved between rows. The move (HMOVE) is made at the very end of a line, where it leaves
; no black comb at the left; there a motion of 8 stands still. Player 1 is the cursor; the missiles are the rails.
; tools/build.py adds the tables and the colours.

VSYNC = $00
VBLANK = $01
WSYNC = $02
NUSIZ0 = $04
NUSIZ1 = $05
COLUP0 = $06
COLUP1 = $07
COLUPF = $08
COLUBK = $09
PF0 = $0D
PF1 = $0E
PF2 = $0F
RESP0 = $10
AUDC0 = $15
AUDF0 = $17
AUDV0 = $19
GRP0 = $1B
GRP1 = $1C
ENAM0 = $1D
ENAM1 = $1E
HMP0 = $20
HMP1 = $21
HMM0 = $22
HMM1 = $23
HMOVE = $2A
HMCLR = $2B
INPT4 = $3C
SWCHA = $280
SWCHB = $282
INTIM = $284
TIM64T = $296

; zero page
cols = $80              ; 8 rows: the queen's column, 255 for none
reach = $88             ; 8 rows, bit 0 on the left: squares with a queen, or that one can get to
found = $90             ; 12 bytes: the ways found, in the order of WAY1 and WAY2
cx = $9C                ; the cursor
cy = $9D
count = $9E             ; queens on the board
nfound = $9F            ; ways found
mode = $A0              ; 0 title, 1 the board, 2 all 92 found
redo = $A1              ; rows whose queens still have to be put back into reach
seek = $A2              ; not 0: eight are down, so look up which way it is
stuck = $A3             ; not 0: no square left
fresh = $A4             ; the way on the board: 0 none, 1 new, 2 found before
hidden = $A5            ; not 0: don't show the marks
blame = $A6             ; the row of the queen who objects, 255 for nobody
anger = $A7             ; frames she goes on blinking
stick = $A8             ; $80 right, $40 left, $20 down, $10 up, 4 Select, 2 Reset, 1 button
press = $A9             ; what has just been pushed, or is held long enough to repeat
again = $AA             ; frames until it repeats
sfx = $AB               ; 2 voices: place in SFX, 0 silent
sfxt = $AD              ; 2 voices: frames left
tall = $AF              ; lines to a row of text
fade = $B0              ; added to the colours after each row of text
card = $B1              ; place in CARDS
curs = $B2              ; the cursor's shape
shape = $B4             ; 8 rows, worked out before each picture: the queen's shape or none,
fine = $BC              ; how far HMOVE takes her,
coarse = $C4            ; how long to wait before placing her,
mask = $CC              ; and the marks. (These last lie over ch, which is done with by then)
ch = $CA                ; 10 characters of text
c1 = $D4                ; text colours: cells 0-4, 5-8, 9
c2 = $D5
c3 = $D6
lc = $D7
fn = $D4                ; (while building text) font pointers
fr = $D6
tmp = $D8
tb = $D9                ; text as playfield bits: 6 columns of 5 rows, bottom row first
row = $D9               ; from here to $E5: the board's kernel, once the text has been shown
kp = $DA                ; the queen's shape in this row
tp = $DC                ; the cursor's
b1 = $DE                ; this row's middle: PF1, PF2, PF0, PF1, PF2
b2 = $DF
b3 = $E0
b4 = $E1
b5 = $E2
bits = $E3
qr = $D9                ; (between pictures) a queen's row and column, and how far a row is from hers
qc = $DA
dist = $DB
; the stack has $F7 to $FF

.org $F000
boot:
	sei
	cld
	ldx #0
	txa
clear:
	dex
	txs
	pha
	bne clear           ; leaves the stack at $FF
	jsr empty_board
	lda #3
	sta cx
	sta cy
	lda #$20            ; the rails are four wide
	sta NUSIZ0
	lda #$25            ; and the cursor is double width
	sta NUSIZ1
	lda #13             ; missiles start one clock before players
	ldx #2
	jsr place
	lda #145
	ldx #3
	jsr place

; ------------------------------------------------------------------------------------------------ the frame
main:
	lda #2
	sta WSYNC
	sta VBLANK
	sta VSYNC
	sta WSYNC
	sta WSYNC
	sta WSYNC
	lda #0
	sta VSYNC
	lda #43
	sta TIM64T
	lda mode
	cmp #1
	bne vb_wait
	jsr hud
	lda cx
	asl
	asl
	asl
	asl
	adc #15             ; one less: double width players start a clock late
	ldx #1
	jsr place
	lda #$80            ; these stand still
	sta HMP1
	sta HMM0
	sta HMM1
	jsr arrays
vb_wait:
	lda INTIM
	bne vb_wait
	sta WSYNC
	sta VBLANK
	ldx mode
	beq cards_title
	dex
	bne cards_over
	jmp screen
cards_title:
	lda #TITLE_CARD
	bne cards           ; always
cards_over:
	lda #OVER_CARD
cards:
	jmp show_cards

after:                  ; the picture is done
	lda #2
	sta WSYNC
	sta VBLANK
	lda #35
	sta TIM64T
	jsr sounds
	jsr controls
os_wait:
	lda INTIM
	bne os_wait
	jmp main

; X: 0 and 1 players, 2 and 3 missiles. A: 0 to 159. Two lines.
place:
	sta HMCLR
	clc
	adc #33
	sta WSYNC
	sec
	nop
place15:
	sbc #15
	bcs place15
	sta RESP0,x
	eor #7
	asl
	asl
	asl
	asl
	sta HMP0,x
	sta WSYNC
	sta HMOVE
	ldx #6
settle:
	dex
	bne settle
	sta HMCLR
	rts

; ------------------------------------------------------------------------------------------------ the rules
controls:
	lda anger
	beq calm
	dec anger
	bne calm
	lda #255
	sta blame
calm:
	lda redo
	bne redoing
	lda seek
	bne seeking
	jmp pushes

redoing:                ; a queen was picked up: two rows a frame, put what the rest can reach back
	jsr one_row
	jsr one_row
	jmp any_left
one_row:
	dec redo
	ldx redo
	lda cols,x
	bmi stay
	jmp cover

seeking:                ; which way is it? Rows 0, 1, 6 and 7 are enough to tell
	lda #0
	sta seek
	lda cols+1
	asl
	asl
	asl
	asl
	ora cols
	sta qr
	lda cols+7
	asl
	asl
	asl
	asl
	ora cols+6
	sta qc
	ldx #92
seek_way:
	dex
	lda WAY1,x
	cmp qr
	bne seek_way
	lda WAY2,x
	cmp qc
	bne seek_way
	txa
	lsr
	lsr
	lsr
	tay
	txa
	and #7
	tax
	lda BIT,x
	and found,y
	bne seen_before
	lda BIT,x
	ora found,y
	sta found,y
	inc nfound
	lda #1
	sta fresh
	lda #SFX_FINISHED
	bne say             ; always
seen_before:
	lda #2
	sta fresh
	lda #SFX_AGAIN
say:
	ldx #0
play:                   ; sound A on voice X
	sta sfx,x
	lda #1
	sta sfxt,x
	rts

stay:
	rts

pushes:
	lda SWCHB           ; bit 0 Reset, bit 1 Select, low when pushed
	eor #3
	and #3
	asl
	tay
	lda SWCHA
	eor #$FF
	and #$F0
	sta tmp
	tya
	ora tmp
	bit INPT4
	bmi no_button
	ora #1
no_button:
	tax
	eor stick
	stx stick
	and stick           ; only what was not down before
	sta press
	bne pushed
	txa
	and #$F0
	beq pushed
	dec again
	bne held
	sta press
	lda #7
	sta again
	bne held            ; always
pushed:
	lda #22
	sta again
held:
	ldx mode
	dex
	beq playing
	lda press           ; a card is up: the button goes on
	lsr
	bcc stay
	lda mode
	beq to_board
	ldx #12             ; all 92 are done: forget them, which clears cx too
	lda #0
forget:
	sta found,x
	dex
	bpl forget
	sta nfound
	sta mode
	rts
to_board:
	inc mode
	; on into empty_board
empty_board:
	lda #0
	sta count
	sta stuck
	sta fresh
	sta redo
	ldx #7
unreach:
	sta reach,x
	dex
	bpl unreach
	lda #255
	sta blame
	ldx #7
unplace:
	sta cols,x
	dex
	bpl unplace
	rts

playing:
	lda press
	lsr
	bcs button
	lsr
	bcs sweep           ; Reset
	lsr
	bcs show_marks      ; Select
	lda press
	bmi right
	asl
	bmi left
	asl
	bmi down
	asl
	bpl pushed_nothing
	dec cy
	jmp wrap
pushed_nothing:
	rts
right:
	inc cx
	jmp wrap
left:
	dec cx
	jmp wrap
down:
	inc cy
wrap:
	lda cx
	and #7
	sta cx
	lda cy
	and #7
	sta cy
	lda #SFX_LOOK
	jmp say
show_marks:
	lda hidden
	eor #1
	sta hidden
	lda #SFX_LOOK
	jmp say
sweep:
	jsr empty_board
	lda #SFX_BACK
	jmp say

button:
	lda count
	cmp #8
	bne not_finished
	lda nfound
	cmp #92
	bne sweep
	inc mode
	rts
not_finished:
	ldx cy
	ldy cx
	tya
	cmp cols,x
	beq pick_up
	lda BIT,y
	and reach,x
	bne refuse
	sty cols,x
	inc count
	jsr cover
	lda count
	cmp #8
	bne not_eight
	sta seek
	rts
not_eight:
	jsr any_left
	lda #SFX_PUT
	ldx stuck
	beq say_it
	lda #SFX_STUCK
say_it:
	jmp say

pick_up:
	lda #255
	sta cols,x
	dec count
	ldx #7
	lda #0
	sta stuck
unreach_all:
	sta reach,x
	dex
	bpl unreach_all
	lda #8
	sta redo
	lda #SFX_BACK
	jmp say

refuse:                 ; the first queen from the top who can get here
	ldx #255
whose:
	inx
	lda cols,x
	bmi whose
	cpx cy
	beq hers
	sec
	sbc cx
	beq hers
	bcs across
	eor #255
	adc #1
across:
	sta dist
	txa
	sec
	sbc cy
	bcs along
	eor #255
	adc #1
along:
	cmp dist
	bne whose
hers:
	stx blame
	lda #32
	sta anger
	lda #SFX_NO
	jmp say

cover:                  ; everything the queen in row X can reach
	stx qr
	lda cols,x
	sta qc
	ldx #7
cover_row:
	txa
	sec
	sbc qr
	beq her_row
	bcs below
	eor #255
	adc #1
below:
	sta dist
	ldy qc
	lda BIT,y
	ora reach,x
	sta reach,x
	tya
	clc
	adc dist
	cmp #8
	bcs no_right
	tay
	lda BIT,y
	ora reach,x
	sta reach,x
no_right:
	lda qc
	sec
	sbc dist
	bcc no_left
	tay
	lda BIT,y
	ora reach,x
	sta reach,x
no_left:
	dex
	bpl cover_row
	rts
her_row:
	lda #255
	sta reach,x
	bne no_left         ; always

any_left:               ; stuck when every square is taken or reached
	lda #255
	ldx #7
and_row:
	and reach,x
	dex
	bpl and_row
	ldx #0
	cmp #255
	bne not_stuck
	inx
not_stuck:
	stx stuck
	rts

arrays:                 ; the rows of the next picture: her shape, her place and the marks
	ldx #<MARKER
	lda count
	cmp #8
	beq no_cursor
	lda hidden
	bne any_cursor
	ldx cy
	ldy cx
	tya
	cmp cols,x
	beq her_cursor
	lda BIT,y
	and reach,x
	beq her_cursor
	ldx #<REFUSED
	bne any_cursor      ; always
her_cursor:
	ldx #<MARKER
	bne any_cursor      ; always
no_cursor:
	ldx #<BLANK
any_cursor:
	stx curs
	ldx #255            ; show the marks, unless they are hidden or all eight are down
	lda hidden
	bne veiled
	lda count
	cmp #8
	bne unveiled
veiled:
	ldx #0
unveiled:
	stx tmp
	ldx #7
array_row:
	ldy cols,x
	bmi no_queen
	lda BIT,y
	eor #255            ; no mark behind her
	and reach,x
	and tmp
	sta mask,x
	lda FINE,y
	sta fine,x
	lda COARSE,y
	sta coarse,x
	lda #<QUEEN
	cpx blame
	bne at_ease
	lda anger
	and #4
	beq not_now
	lda #<QUEEN
	bne at_ease         ; always
not_now:
	lda #<BLANK
at_ease:
	sta shape,x
	dex
	bpl array_row
	rts
no_queen:
	lda reach,x
	and tmp
	sta mask,x
	lda #<BLANK
	sta shape,x
	lda #6
	sta coarse,x
	dex
	bpl array_row
	rts

sounds:
	ldx #1
voice:
	ldy sfx,x
	beq hush
	dec sfxt,x
	bne next_voice
	lda SFX,y           ; frames, 0 to end
	beq ended
	sta sfxt,x
	lda SFX+1,y
	sta AUDV0,x
	lsr
	lsr
	lsr
	lsr
	sta AUDC0,x
	lda SFX+2,y
	sta AUDF0,x
	iny
	iny
	iny
	sty sfx,x
	bne next_voice      ; always
ended:
	sta sfx,x
hush:
	lda #0
	sta AUDV0,x
next_voice:
	dex
	bpl voice
	rts

; ------------------------------------------------------------------------------------------------ text
hud:                    ; queens down of 8, and ways found of 92
	ldx #SPACE
	stx ch
	stx ch+4
	lda count
	sta ch+1
	lda #SLASH
	sta ch+2
	sta ch+7
	lda #8
	sta ch+3
	lda #9
	sta ch+8
	lda #2
	sta ch+9
	lda nfound
	ldy #5
	jsr number
	jsr build
	lda #TEXT_COLOR
	ldx stuck
	beq can_go
	lda #STUCK_COLOR
can_go:
	ldx #FOUND_COLOR
	ldy fresh
	beq plain
	lda #GOOD_COLOR
	tax
	dey
	beq plain
	ldx #OLD_COLOR
plain:
	sta c1
	stx c2
	stx c3
	lda #2
	sta tall
	lda #0
	sta fade
	rts

number:                 ; A, under 100, to ch + Y in two characters
	ldx #SPACE
	stx ch,y            ; SPACE is glyph 10, and also the tens' first count
	ldx #0
	sec
ten:
	sbc #10
	bcc units
	inx
	bne ten             ; always
units:
	adc #10
	sta ch+1,y
	txa
	beq one_digit
	sta ch,y
one_digit:
	rts

build:                  ; ch to tb, about 1000 cycles
	lda #<FONT
	sta fn
	lda #<FONT_BACK
	sta fr
	lda #>FONT
	sta fn+1
	lda #>FONT_BACK
	sta fr+1
	ldx #4
build_row:
;BUILD
	clc
	lda fn
	adc #GLYPHS
	sta fn
	bcc same_page
	inc fn+1
	clc
same_page:
	lda fr
	adc #GLYPHS
	sta fr
	bcc same_page_too
	inc fr+1
same_page_too:
	dex
	bmi built
	jmp build_row
built:
	rts

text:                   ; shows tb: 5 rows of `tall` lines, each with a dark line under it
	ldx #4
	lda tall
	sta lc
text_line:
	sta WSYNC
	ldy c1
	sty COLUPF
	lda tb,x
	sta PF0
	lda tb+5,x
	sta PF1
	lda tb+10,x
	sta PF2             ; 27
	lda tb+15,x
	sta PF0             ; 34: the left half's PF0 is past
	ldy c2
	lda tb+20,x
	sta PF1             ; 44
	lda tb              ; 3 cycles
	sty COLUPF          ; 50: in the gap before cell 5
	lda tb+25,x
	sta PF2             ; 57
	ldy c3
	dec lc
	sty COLUPF          ; 68: in the gap before cell 9
	bne text_line
	lda #0
	sta WSYNC
	sta PF0
	sta PF1
	sta PF2
	clc
	lda c1
	adc fade
	sta c1
	clc
	lda c2
	adc fade
	sta c2
	clc
	lda c3
	adc fade
	sta c3
	lda tall
	sta lc
	dex
	bpl text_line
	rts

show_cards:             ; A: the place in CARDS
	sta card
next_card:
	sta WSYNC
	lda #CARD_TIME
	sta TIM64T
	ldx card
	lda CARDS,x         ; lines to a row, 0 to end
	beq cards_done
	sta tall
	lda CARDS+1,x
	sta fade
	ldy #0
label:
	lda CARDS+4,x
	sta ch,y
	inx
	iny
	cpy #10
	bne label
	jsr build
	ldx card
	lda CARDS+2,x
	sta c1
	lda CARDS+3,x
	sta c2
	sta c3
	txa
	clc
	adc #14
	sta card
card_wait:
	lda INTIM
	bne card_wait
	jsr text
	jmp next_card
cards_done:
	ldy CARDS+1,x       ; lines left
fill:
	sta WSYNC
	dey
	bne fill
	jmp after

; ------------------------------------------------------------------------------------------------ the board
screen:
	sta WSYNC
	jsr text
	lda #>QUEEN
	sta kp+1
	sta tp+1
	lda #255
	sta row
	sta WSYNC
	sta WSYNC
	sta WSYNC
	lda #DARK
	sta COLUBK
	lda #LIGHT
	sta COLUPF
	lda #QUEEN_COLOR
	ldx fresh
	beq still_white
	lda #GOOD_COLOR
still_white:
	sta COLUP0
	sta COLUP1
	lda #2
	sta ENAM0
	sta ENAM1
next_row:               ; four lines
	sta WSYNC
	lda #0
	sta PF1
	sta PF2
	sta GRP0
	sta GRP1
	ldy row
	iny
	cpy #8
	bne more_rows
	jmp board_done
more_rows:
	sty row             ; 26
	lda shape,y
	sta kp              ; 33
	lda #<BLANK
	cpy cy
	bne not_there
	lda curs
not_there:
	sta tp              ; 46
	tya
	and #1
	tax                 ; which way the checks go, until the next row
	lda fine,y
	sta HMP0            ; 59
	lda mask,y
	sta bits            ; 66
	lda coarse,y        ; 70
	sta WSYNC
	sec
wait_for_her:
	sbc #1
	bne wait_for_her
	sta RESP0
	sta WSYNC
	lda bits            ; this line is counted: the move has to come at its very end
	and #3
	tay
	lda NORMAL,y
	eor CHECK1,x
	sta b1              ; 18
	lda bits
	lsr
	lsr
	sta bits
	and #3
	tay
	lda BACK,y
	eor CHECK2,x
	sta b2              ; 43
	lda bits
	lsr
	lsr
	sta bits
	and #1
	tay
	lda NORMAL,y        ; 61
	eor CHECK3,x        ; 65
	nop
	sta b3              ; 70
	sta HMOVE           ; 73
	sta WSYNC
	lda bits
	lsr
	sta bits
	and #3
	tay
	lda NORMAL,y
	eor CHECK4,x
	sta b4
	lda bits
	lsr
	lsr
	tay
	lda BACK,y
	eor CHECK5,x
	sta b5
	ldy #16
upper:                  ; the check's top
	sta WSYNC
	lda (kp),y
	sta GRP0
	lda (tp),y
	sta GRP1
	lda CHECK1,x
	sta PF1             ; 23
	lda CHECK2,x
	sta PF2             ; 30
	lda CHECK3,x
	sta PF0             ; 37: past the left half's
	lda CHECK4,x
	sta PF1             ; 44
	lda CHECK5,x
	sta PF2             ; 51
	lda #0
	sta PF0             ; 56: ready for the next line
	dey
	cpy #13
	bne upper
middle:                 ; its middle, with the marks
	sta WSYNC
	lda (kp),y
	sta GRP0
	lda (tp),y
	sta GRP1
	lda b1
	sta PF1             ; 22
	lda b2
	sta PF2             ; 28
	lda b3
	sta PF0             ; 34
	lda b4
	sta PF1             ; 40
	nop
	nop
	lda b5
	sta PF2             ; 50
	lda #0
	sta PF0             ; 55
	dey
	cpy #2
	bne middle
lower:                  ; its bottom
	sta WSYNC
	lda (kp),y
	sta GRP0
	lda (tp),y
	sta GRP1
	lda CHECK1,x
	sta PF1
	lda CHECK2,x
	sta PF2
	lda CHECK3,x
	sta PF0
	lda CHECK4,x
	sta PF1
	lda CHECK5,x
	sta PF2
	lda #0
	sta PF0
	dey
	bpl lower
	jmp next_row
board_done:
	sta WSYNC
	sta WSYNC
	sta WSYNC
	lda #0
	sta COLUBK
	sta ENAM0
	sta ENAM1
	ldy #SCREEN_FILL
	jmp fill

;DATA
;TABLES

.org $FFFC
	.word boot
	.word boot
