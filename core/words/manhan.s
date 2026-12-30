# transpiling core/src/manhan.f on 2026/12/26 09:13:52

# \# # SPDX-License-Identifier: GPL-3.0-only
# manhan: the Tower of Hanoi and a rolling Mandelbrot as two tasks on the
# left half of a wide terminal, the operator's prompt on the right half.
# Transpiled to core/words/manhan.s, included by rv/mcu/qemu/dict_mcu.inc.
# Needs emit as a user defer (udefer) and task slots 1 and 2.
# From examples/hanoi.frt, examples/mandel-roll.frt, examples/hanoi-mandel.frt.
#
# The terminal must have left and right margins (DECLRMM, mode 69, and
# DECSLRM): Ghostty, iTerm2 or xterm, not macOS Terminal. It must be
# manhan.width columns by manhan.bottom rows (170 x 40).
#
# cols 1-80, rows 1-11      task 1: Hanoi, 6 disks
# cols 1-80, rows 13-40     task 2: the Mandelbrot, scrolling in its box
# col 81                    the divider
# cols 82-170, rows 1-40    the operator: prompt and output, scrolling
#
# usage:  manhan        start; the prompt carries on on the right
# manhan.stop   stop both tasks, the prompt gets the whole screen
# manhan2       built with HARTN > 1: the same, and hart 1 ready to take
# the Mandelbrot over: 2 -task 1 +hart; back: 1 -hart 2 +task
# manhan2.stop  stop manhan2 (or manhan3)
# manhan3       built with HARTN > 1: the same, step by step, played
# (rv/mcu/qemu/play.md)
# clear         clear the right half (the whole screen without manhan)
#
# The tasks' emit, manhan.emit, does not pause, so they switch only in ms:
# what a task draws between two ms is never split. The operator's emit,
# manhan.op.emit, pauses once a character and then sends its margins, rows,
# place and the character in one go. Every burst sets the margins and rows
# it needs and places the cursor first, so none moves the cursor under
# another. With a second hart drawing, not pausing is not enough: every
# burst takes the screen lock (manhan.lock). The { .if HARTN > 1 } lines
# go to manhan.s as they are: the hart words exist only in such a build.

# ANSI: manhan carries its own; lib/hardware/vt100.frt is not in the image.
# Sent with manhan.emit, not emit: in the operator, emit is manhan.op.emit,
# which uses these words.

# ================================================================================
# #27 constant manhan.esc
# ================================================================================
CONSTANT "manhan.esc", MANHANDOTESC, 0x1B
END MANHANDOTESC

# ================================================================================
# :~ manhan.emit \# ( c-char -- ) send a character, no pause
# ================================================================================
NOCOLON "manhan.emit", MANHANDOTEMIT /* ( c-char -- ) send a character, no pause */
    # begin serial-emit? until serial-emit ;
1:  .word XT_SERIAL_EMITQ, XT_DOCONDBRANCH, 1b, XT_SERIAL_EMIT, XT_EXIT
END MANHANDOTEMIT

# ================================================================================
# :~ manhan.csi \# ( -- ) start an ANSI control sequence: ESC [
# ================================================================================
NOCOLON "manhan.csi", MANHANDOTCSI /* ( -- ) start an ANSI control sequence: ESC [ */
    # manhan.esc manhan.emit [char] [ manhan.emit ;
    .word XT_MANHANDOTESC, XT_MANHANDOTEMIT, XT_DOLITERAL, 0x5B, XT_MANHANDOTEMIT, XT_EXIT
END MANHANDOTCSI

# ================================================================================
# :~ manhan.digit \# ( u-0-9 -- ) send one decimal digit
# ================================================================================
NOCOLON "manhan.digit", MANHANDOTDIGIT /* ( u-0-9 -- ) send one decimal digit */
/*
   Not <# #s #>: the operator's emit calls this, and the hold buffer is the
   one a number being typed (. hex. u.r) is still in. 0 to 999, BASE not used.
*/
    # [char] 0 + manhan.emit ;
    .word XT_DOLITERAL, 0x30, XT_PLUS, XT_MANHANDOTEMIT, XT_EXIT
END MANHANDOTDIGIT

# ================================================================================
# :~ manhan.n \# ( u-n -- ) send u-n, 0 to 999, in decimal, no space
# ================================================================================
NOCOLON "manhan.n", MANHANDOTN /* ( u-n -- ) send u-n, 0 to 999, in decimal, no space */
    # dup #99 > if dup #100 / manhan.digit then
    .word XT_DUP, XT_DOLITERAL, 0x63, XT_GREATER, XT_DOCONDBRANCH, 1f, XT_DUP, XT_DOLITERAL, 0x64, XT_SLASH, XT_MANHANDOTDIGIT
1:
    # dup #9 > if dup #10 / #10 mod manhan.digit then
    .word XT_DUP, XT_DOLITERAL, 0x9, XT_GREATER, XT_DOCONDBRANCH, 2f, XT_DUP, XT_DOLITERAL, 0xA, XT_SLASH, XT_DOLITERAL, 0xA, XT_MOD, XT_MANHANDOTDIGIT
2:
    # #10 mod manhan.digit ;
    .word XT_DOLITERAL, 0xA, XT_MOD, XT_MANHANDOTDIGIT, XT_EXIT
END MANHANDOTN

# ================================================================================
# :~ manhan.sep.n \# ( u-n -- ) send ; and u-n
# ================================================================================
NOCOLON "manhan.sep.n", MANHANDOTSEPDOTN /* ( u-n -- ) send ; and u-n */
    # [char] ; manhan.emit manhan.n ;
    .word XT_DOLITERAL, 0x3B, XT_MANHANDOTEMIT, XT_MANHANDOTN, XT_EXIT
END MANHANDOTSEPDOTN

# ================================================================================
# :~ manhan.at \# ( u-col u-row -- ) cursor to column, row, both from 0
# ================================================================================
NOCOLON "manhan.at", MANHANDOTAT /* ( u-col u-row -- ) cursor to column, row, both from 0 */
    # 1+ manhan.csi manhan.n 1+ manhan.sep.n [char] H manhan.emit ;
    .word XT_1PLUS, XT_MANHANDOTCSI, XT_MANHANDOTN, XT_1PLUS, XT_MANHANDOTSEPDOTN, XT_DOLITERAL, 0x48, XT_MANHANDOTEMIT, XT_EXIT
END MANHANDOTAT

# ================================================================================
# :~ manhan.page \# ( -- ) cursor top left, then clear the screen
# ================================================================================
NOCOLON "manhan.page", MANHANDOTPAGE /* ( -- ) cursor top left, then clear the screen */
/*
   $4A is J: snag 90, amforth-shell turns [char] J into [char] j
*/
    # 0 0 manhan.at manhan.csi [char] 2 manhan.emit $4A manhan.emit ;
    .word XT_ZERO, XT_ZERO, XT_MANHANDOTAT, XT_MANHANDOTCSI, XT_DOLITERAL, 0x32, XT_MANHANDOTEMIT, XT_DOLITERAL, 0x4A, XT_MANHANDOTEMIT, XT_EXIT
END MANHANDOTPAGE

# ================================================================================
# :~ manhan.sgr \# ( u-n -- ) set a display attribute
# ================================================================================
NOCOLON "manhan.sgr", MANHANDOTSGR /* ( u-n -- ) set a display attribute */
    # manhan.csi manhan.n [char] m manhan.emit ;
    .word XT_MANHANDOTCSI, XT_MANHANDOTN, XT_DOLITERAL, 0x6D, XT_MANHANDOTEMIT, XT_EXIT
END MANHANDOTSGR

# ================================================================================
# :~ manhan.fg \# ( u-colour -- ) text colour, 0 to 7
# ================================================================================
NOCOLON "manhan.fg", MANHANDOTFG /* ( u-colour -- ) text colour, 0 to 7 */
    # #30 + manhan.sgr ;
    .word XT_DOLITERAL, 0x1E, XT_PLUS, XT_MANHANDOTSGR, XT_EXIT
END MANHANDOTFG

# ================================================================================
# :~ manhan.bg \# ( u-colour -- ) background colour, 0 to 7
# ================================================================================
NOCOLON "manhan.bg", MANHANDOTBG /* ( u-colour -- ) background colour, 0 to 7 */
    # #40 + manhan.sgr ;
    .word XT_DOLITERAL, 0x28, XT_PLUS, XT_MANHANDOTSGR, XT_EXIT
END MANHANDOTBG

# ================================================================================
# :~ manhan.normal \# ( -- ) default colours
# ================================================================================
NOCOLON "manhan.normal", MANHANDOTNORMAL /* ( -- ) default colours */
    # 0 manhan.sgr ;
    .word XT_ZERO, XT_MANHANDOTSGR, XT_EXIT
END MANHANDOTNORMAL

# ====================================================================================
# :~ manhan.region \# ( u-top u-bottom -- ) only rows u-top to u-bottom scroll, from 1
# ====================================================================================
NOCOLON "manhan.region", MANHANDOTREGION /* ( u-top u-bottom -- ) only rows u-top to u-bottom scroll, from 1 */
    # swap manhan.csi manhan.n manhan.sep.n [char] r manhan.emit ;
    .word XT_SWAP, XT_MANHANDOTCSI, XT_MANHANDOTN, XT_MANHANDOTSEPDOTN, XT_DOLITERAL, 0x72, XT_MANHANDOTEMIT, XT_EXIT
END MANHANDOTREGION

# ================================================================================
# :~ manhan.region.off \# ( -- ) the whole screen scrolls again
# ================================================================================
NOCOLON "manhan.region.off", MANHANDOTREGIONDOTOFF /* ( -- ) the whole screen scrolls again */
    # manhan.csi [char] r manhan.emit ;
    .word XT_MANHANDOTCSI, XT_DOLITERAL, 0x72, XT_MANHANDOTEMIT, XT_EXIT
END MANHANDOTREGIONDOTOFF

# ========================================================================================
# :~ manhan.margins \# ( u-left u-right -- ) only columns u-left to u-right scroll, from 1
# ========================================================================================
NOCOLON "manhan.margins", MANHANDOTMARGINS /* ( u-left u-right -- ) only columns u-left to u-right scroll, from 1 */
    # swap manhan.csi manhan.n manhan.sep.n [char] s manhan.emit ;
    .word XT_SWAP, XT_MANHANDOTCSI, XT_MANHANDOTN, XT_MANHANDOTSEPDOTN, XT_DOLITERAL, 0x73, XT_MANHANDOTEMIT, XT_EXIT
END MANHANDOTMARGINS

# ================================================================================
# :~ manhan.mode \# ( u-mode c-set -- ) DEC private mode u-mode on (h) or off (l)
# ================================================================================
NOCOLON "manhan.mode", MANHANDOTMODE /* ( u-mode c-set -- ) DEC private mode u-mode on (h) or off (l) */
    # manhan.csi [char] ? manhan.emit swap manhan.n manhan.emit ;
    .word XT_MANHANDOTCSI, XT_DOLITERAL, 0x3F, XT_MANHANDOTEMIT, XT_SWAP, XT_MANHANDOTN, XT_MANHANDOTEMIT, XT_EXIT
END MANHANDOTMODE

# ================================================================================
# :~ manhan.margins.on \# ( -- ) allow left and right margins: DECLRMM
# ================================================================================
NOCOLON "manhan.margins.on", MANHANDOTMARGINSDOTON /* ( -- ) allow left and right margins: DECLRMM */
    # #69 [char] h manhan.mode ;
    .word XT_DOLITERAL, 0x45, XT_DOLITERAL, 0x68, XT_MANHANDOTMODE, XT_EXIT
END MANHANDOTMARGINSDOTON

# ================================================================================
# :~ manhan.margins.off \# ( -- ) no left and right margins
# ================================================================================
NOCOLON "manhan.margins.off", MANHANDOTMARGINSDOTOFF /* ( -- ) no left and right margins */
    # #69 [char] l manhan.mode ;
    .word XT_DOLITERAL, 0x45, XT_DOLITERAL, 0x6C, XT_MANHANDOTMODE, XT_EXIT
END MANHANDOTMARGINSDOTOFF

# ================================================================================
# :~ manhan.cursor.off \# ( -- ) hide the cursor
# ================================================================================
NOCOLON "manhan.cursor.off", MANHANDOTCURSORDOTOFF /* ( -- ) hide the cursor */
    # #25 [char] l manhan.mode ;
    .word XT_DOLITERAL, 0x19, XT_DOLITERAL, 0x6C, XT_MANHANDOTMODE, XT_EXIT
END MANHANDOTCURSORDOTOFF

# ================================================================================
# :~ manhan.cursor.on \# ( -- ) show the cursor
# ================================================================================
NOCOLON "manhan.cursor.on", MANHANDOTCURSORDOTON /* ( -- ) show the cursor */
    # #25 [char] h manhan.mode ;
    .word XT_DOLITERAL, 0x19, XT_DOLITERAL, 0x68, XT_MANHANDOTMODE, XT_EXIT
END MANHANDOTCURSORDOTON

# ================================================================================
# :~ manhan.cursor.shape \# ( u-shape -- ) 2 a steady block, 0 the terminal's own
# ================================================================================
NOCOLON "manhan.cursor.shape", MANHANDOTCURSORDOTSHAPE /* ( u-shape -- ) 2 a steady block, 0 the terminal's own */
    # manhan.csi manhan.n bl manhan.emit [char] q manhan.emit ;
    .word XT_MANHANDOTCSI, XT_MANHANDOTN, XT_BL, XT_MANHANDOTEMIT, XT_DOLITERAL, 0x71, XT_MANHANDOTEMIT, XT_EXIT
END MANHANDOTCURSORDOTSHAPE

# the screen

# ================================================================================
# #170 constant manhan.width
# ================================================================================
CONSTANT "manhan.width", MANHANDOTWIDTH, 0xAA
END MANHANDOTWIDTH
# ================================================================================
# #40 constant manhan.bottom
# ================================================================================
CONSTANT "manhan.bottom", MANHANDOTBOTTOM, 0x28
END MANHANDOTBOTTOM
# ================================================================================
# #81 constant manhan.split
# ================================================================================
CONSTANT "manhan.split", MANHANDOTSPLIT, 0x51
END MANHANDOTSPLIT
# ================================================================================
# #13 constant manhan.mandel.top
# ================================================================================
CONSTANT "manhan.mandel.top", MANHANDOTMANDELDOTTOP, 0xD
END MANHANDOTMANDELDOTTOP
# ================================================================================
# 6 constant manhan.disks
# ================================================================================
CONSTANT "manhan.disks", MANHANDOTDISKS, 0x6
END MANHANDOTDISKS

# the operator's box: its own cursor, from 1

# ================================================================================
# variable manhan.op.col
# ================================================================================
VARIABLE "manhan.op.col", MANHANDOTOPDOTCOL
END MANHANDOTOPDOTCOL
# ================================================================================
# variable manhan.op.row
# ================================================================================
VARIABLE "manhan.op.row", MANHANDOTOPDOTROW
END MANHANDOTOPDOTROW

# ================================================================================
# :~ manhan.op.left \# ( -- u-col ) the box's first column
# ================================================================================
NOCOLON "manhan.op.left", MANHANDOTOPDOTLEFT /* ( -- u-col ) the box's first column */
    # manhan.split 1+ ;
    .word XT_MANHANDOTSPLIT, XT_1PLUS, XT_EXIT
END MANHANDOTOPDOTLEFT

# ================================================================================
# :~ manhan.op.place \# ( -- ) the cursor to the operator's place
# ================================================================================
NOCOLON "manhan.op.place", MANHANDOTOPDOTPLACE /* ( -- ) the cursor to the operator's place */
    # manhan.op.col @ 1- manhan.op.row @ 1- manhan.at ;
    .word XT_MANHANDOTOPDOTCOL, XT_FETCH, XT_1MINUS, XT_MANHANDOTOPDOTROW, XT_FETCH, XT_1MINUS, XT_MANHANDOTAT, XT_EXIT
END MANHANDOTOPDOTPLACE

# the screen lock: one burst at a time. The terminal has one cursor and
# every burst moves it: hidden for the burst, then back where the operator
# types, shown, a steady block.

# ================================================================================
# variable manhan.held
# ================================================================================
VARIABLE "manhan.held", MANHANDOTHELD
END MANHANDOTHELD
# ================================================================================
# variable manhan.run
# ================================================================================
VARIABLE "manhan.run", MANHANDOTRUN
END MANHANDOTRUN

.if HARTN > 1
# ================================================================================
# :~ manhan.take \# ( -- ) take the screen
# ================================================================================
NOCOLON "manhan.take", MANHANDOTTAKE /* ( -- ) take the screen */
    # manhan.held hart.lock ;
    .word XT_MANHANDOTHELD, XT_HARTDOTLOCK, XT_EXIT
END MANHANDOTTAKE

# ================================================================================
# :~ manhan.give \# ( -- ) give the screen back
# ================================================================================
NOCOLON "manhan.give", MANHANDOTGIVE /* ( -- ) give the screen back */
    # manhan.held hart.unlock ;
    .word XT_MANHANDOTHELD, XT_HARTUNLOCK, XT_EXIT
END MANHANDOTGIVE
.else
# ==================================================================================
# :~ manhan.take \# ( -- ) one hart: tasks that do not pause in a burst need no lock
# ==================================================================================
NOCOLON "manhan.take", MANHANDOTTAKE /* ( -- ) one hart: tasks that do not pause in a burst need no lock */
    # ;
    .word XT_EXIT
END MANHANDOTTAKE

# ================================================================================
# :~ manhan.give \# ( -- ) one hart: nothing to give back
# ================================================================================
NOCOLON "manhan.give", MANHANDOTGIVE /* ( -- ) one hart: nothing to give back */
    # ;
    .word XT_EXIT
END MANHANDOTGIVE
.endif

# ================================================================================
# :~ manhan.lock \# ( -- ) take the screen for one burst, the cursor hidden
# ================================================================================
NOCOLON "manhan.lock", MANHANDOTLOCK /* ( -- ) take the screen for one burst, the cursor hidden */
    # manhan.take manhan.cursor.off ;
    .word XT_MANHANDOTTAKE, XT_MANHANDOTCURSORDOTOFF, XT_EXIT
END MANHANDOTLOCK

# ======================================================================================
# :~ manhan.unlock \# ( -- ) cursor shown at the operator's place; the screen given back
# ======================================================================================
NOCOLON "manhan.unlock", MANHANDOTUNLOCK /* ( -- ) cursor shown at the operator's place; the screen given back */
    # manhan.op.place manhan.cursor.on manhan.give ;
    .word XT_MANHANDOTOPDOTPLACE, XT_MANHANDOTCURSORDOTON, XT_MANHANDOTGIVE, XT_EXIT
END MANHANDOTUNLOCK

# Hanoi: pegs 0 1 2, a disk's height 0 is the bottom one

# ================================================================================
# 6 constant hanoi.max
# ================================================================================
CONSTANT "hanoi.max", HANOIDOTMAX, 0x6
END HANOIDOTMAX
# ================================================================================
# #10 constant hanoi.base.y
# ================================================================================
CONSTANT "hanoi.base.y", HANOIDOTBASEDOTY, 0xA
END HANOIDOTBASEDOTY
# ================================================================================
# 1 constant hanoi.lift.y
# ================================================================================
CONSTANT "hanoi.lift.y", HANOIDOTLIFTDOTY, 0x1
END HANOIDOTLIFTDOTY
# ================================================================================
# #25 constant hanoi.delay
# ================================================================================
CONSTANT "hanoi.delay", HANOIDOTDELAY, 0x19
END HANOIDOTDELAY

# ================================================================================
# :~ hanoi.x \# ( u-peg -- u-col ) a peg's column
# ================================================================================
NOCOLON "hanoi.x", HANOIDOTX /* ( u-peg -- u-col ) a peg's column */
    # #26 * #13 + ;
    .word XT_DOLITERAL, 0x1A, XT_STAR, XT_DOLITERAL, 0xD, XT_PLUS, XT_EXIT
END HANOIDOTX

# ================================================================================
# :~ hanoi.y \# ( u-height -- u-row ) the row of a disk at that height
# ================================================================================
NOCOLON "hanoi.y", HANOIDOTY /* ( u-height -- u-row ) the row of a disk at that height */
    # hanoi.base.y 1- swap - ;
    .word XT_HANOIDOTBASEDOTY, XT_1MINUS, XT_SWAP, XT_MINUS, XT_EXIT
END HANOIDOTY

# ================================================================================
# :~ hanoi.pole.top \# ( -- u-row ) the top row of a pole
# ================================================================================
NOCOLON "hanoi.pole.top", HANOIDOTPOLEDOTTOP /* ( -- u-row ) the top row of a pole */
    # hanoi.max hanoi.y ;
    .word XT_HANOIDOTMAX, XT_HANOIDOTY, XT_EXIT
END HANOIDOTPOLEDOTTOP

# ================================================================================
# :~ hanoi.colour \# ( u-disk -- u-colour ) red to cyan
# ================================================================================
NOCOLON "hanoi.colour", HANOIDOTCOLOUR /* ( u-disk -- u-colour ) red to cyan */
    # 6 mod 1+ ;
    .word XT_DOLITERAL, 0x6, XT_MOD, XT_1PLUS, XT_EXIT
END HANOIDOTCOLOUR

# ================================================================================
# #18 nvariable hanoi.disks
# ================================================================================
NVARIABLE "hanoi.disks", HANOIDOTDISKS, 18
END HANOIDOTDISKS
# ================================================================================
# 3 nvariable hanoi.heights
# ================================================================================
NVARIABLE "hanoi.heights", HANOIDOTHEIGHTS, 3
END HANOIDOTHEIGHTS

# ================================================================================
# :~ hanoi.height \# ( u-peg -- a-height ) number of disks on a peg
# ================================================================================
NOCOLON "hanoi.height", HANOIDOTHEIGHT /* ( u-peg -- a-height ) number of disks on a peg */
    # cells hanoi.heights + ;
    .word XT_CELLS, XT_HANOIDOTHEIGHTS, XT_PLUS, XT_EXIT
END HANOIDOTHEIGHT

# ================================================================================
# :~ hanoi.slot \# ( u-peg u-height -- a-slot ) a place for a disk
# ================================================================================
NOCOLON "hanoi.slot", HANOIDOTSLOT /* ( u-peg u-height -- a-slot ) a place for a disk */
    # swap hanoi.max * + cells hanoi.disks + ;
    .word XT_SWAP, XT_HANOIDOTMAX, XT_STAR, XT_PLUS, XT_CELLS, XT_HANOIDOTDISKS, XT_PLUS, XT_EXIT
END HANOIDOTSLOT

# ================================================================================
# :~ hanoi.top \# ( u-peg -- a-slot ) the next free place on a peg
# ================================================================================
NOCOLON "hanoi.top", HANOIDOTTOP /* ( u-peg -- a-slot ) the next free place on a peg */
    # dup hanoi.height @ hanoi.slot ;
    .word XT_DUP, XT_HANOIDOTHEIGHT, XT_FETCH, XT_HANOIDOTSLOT, XT_EXIT
END HANOIDOTTOP

# ================================================================================
# :~ hanoi.push \# ( u-disk u-peg -- ) put a disk on a peg
# ================================================================================
NOCOLON "hanoi.push", HANOIDOTPUSH /* ( u-disk u-peg -- ) put a disk on a peg */
    # tuck hanoi.top ! 1 swap hanoi.height +! ;
    .word XT_TUCK, XT_HANOIDOTTOP, XT_STORE, XT_ONE, XT_SWAP, XT_HANOIDOTHEIGHT, XT_PLUSSTORE, XT_EXIT
END HANOIDOTPUSH

# ================================================================================
# :~ hanoi.pop \# ( u-peg -- u-disk ) take the top disk off a peg
# ================================================================================
NOCOLON "hanoi.pop", HANOIDOTPOP /* ( u-peg -- u-disk ) take the top disk off a peg */
    # -1 over hanoi.height +! hanoi.top @ ;
    .word XT_MINUSONE, XT_OVER, XT_HANOIDOTHEIGHT, XT_PLUSSTORE, XT_HANOIDOTTOP, XT_FETCH, XT_EXIT
END HANOIDOTPOP

# drawing: disk k is 2k+1 characters wide, centred on u-col

# ================================================================================
# :~ hanoi.left \# ( u-disk u-col u-row -- u-disk ) cursor to a disk's left end
# ================================================================================
NOCOLON "hanoi.left", HANOIDOTLEFT /* ( u-disk u-col u-row -- u-disk ) cursor to a disk's left end */
    # >r over - r> manhan.at ;
    .word XT_TO_R, XT_OVER, XT_MINUS, XT_R_FROM, XT_MANHANDOTAT, XT_EXIT
END HANOIDOTLEFT

# ================================================================================
# :~ hanoi.chars \# ( u-disk c-char -- ) a disk's width of c-char
# ================================================================================
NOCOLON "hanoi.chars", HANOIDOTCHARS /* ( u-disk c-char -- ) a disk's width of c-char */
    # swap 2* 1+ 0 ?do dup emit loop drop ;
    .word XT_SWAP, XT_2STAR, XT_1PLUS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_DUP, XT_EMIT, XT_DOLOOP, 2b
1:  .word XT_DROP, XT_EXIT
END HANOIDOTCHARS

# ================================================================================
# :~ hanoi.show \# ( u-disk u-col u-row -- ) draw a disk
# ================================================================================
NOCOLON "hanoi.show", HANOIDOTSHOW /* ( u-disk u-col u-row -- ) draw a disk */
    # hanoi.left
    .word XT_HANOIDOTLEFT
    # dup hanoi.colour manhan.fg
    .word XT_DUP, XT_HANOIDOTCOLOUR, XT_MANHANDOTFG
    # [char] = hanoi.chars
    .word XT_DOLITERAL, 0x3D, XT_HANOIDOTCHARS
    # manhan.normal ;
    .word XT_MANHANDOTNORMAL, XT_EXIT
END HANOIDOTSHOW

# ================================================================================
# :~ hanoi.hide \# ( u-disk u-col u-row -- ) rub out a disk
# ================================================================================
NOCOLON "hanoi.hide", HANOIDOTHIDE /* ( u-disk u-col u-row -- ) rub out a disk */
    # hanoi.left bl hanoi.chars ;
    .word XT_HANOIDOTLEFT, XT_BL, XT_HANOIDOTCHARS, XT_EXIT
END HANOIDOTHIDE

# ================================================================================
# :~ hanoi.floor \# ( -- ) the floor under the pegs
# ================================================================================
NOCOLON "hanoi.floor", HANOIDOTFLOOR /* ( -- ) the floor under the pegs */
    # 0 hanoi.base.y manhan.at #79 0 ?do [char] - emit loop ;
    .word XT_ZERO, XT_HANOIDOTBASEDOTY, XT_MANHANDOTAT, XT_DOLITERAL, 0x4F, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_DOLITERAL, 0x2D, XT_EMIT, XT_DOLOOP, 2b
1:  .word XT_EXIT
END HANOIDOTFLOOR

# ================================================================================
# :~ hanoi.poles \# ( -- ) the three poles
# ================================================================================
NOCOLON "hanoi.poles", HANOIDOTPOLES /* ( -- ) the three poles */
    # 3 0 ?do
    .word XT_DOLITERAL, 0x3, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
        # hanoi.max 1+ 0 ?do
        .word XT_HANOIDOTMAX, XT_1PLUS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
4:
            # j hanoi.x i hanoi.y manhan.at [char] | emit
            .word XT_J, XT_HANOIDOTX, XT_I, XT_HANOIDOTY, XT_MANHANDOTAT, XT_DOLITERAL, 0x7C, XT_EMIT
        # loop
        .word XT_DOLOOP, 4b
3:
    # loop ;
    .word XT_DOLOOP, 2b
1:  .word XT_EXIT
END HANOIDOTPOLES

# the disk on the move

# ================================================================================
# variable hanoi.disk
# ================================================================================
VARIABLE "hanoi.disk", HANOIDOTDISK
END HANOIDOTDISK
# ================================================================================
# variable hanoi.col
# ================================================================================
VARIABLE "hanoi.col", HANOIDOTCOL
END HANOIDOTCOL
# ================================================================================
# variable hanoi.row
# ================================================================================
VARIABLE "hanoi.row", HANOIDOTROW
END HANOIDOTROW

# ================================================================================
# :~ hanoi.here \# ( -- u-disk u-col u-row ) the moving disk and where it is
# ================================================================================
NOCOLON "hanoi.here", HANOIDOTHERE /* ( -- u-disk u-col u-row ) the moving disk and where it is */
    # hanoi.disk @ hanoi.col @ hanoi.row @ ;
    .word XT_HANOIDOTDISK, XT_FETCH, XT_HANOIDOTCOL, XT_FETCH, XT_HANOIDOTROW, XT_FETCH, XT_EXIT
END HANOIDOTHERE

# ================================================================================
# :~ hanoi.mend \# ( -- ) draw the pole again where the disk was
# ================================================================================
NOCOLON "hanoi.mend", HANOIDOTMEND /* ( -- ) draw the pole again where the disk was */
/*
   hiding a disk on a peg rubs out the pole too: draw it again
*/
    # hanoi.row @ hanoi.pole.top < if exit then
    .word XT_HANOIDOTROW, XT_FETCH, XT_HANOIDOTPOLEDOTTOP, XT_LESS, XT_DOCONDBRANCH, 1f, XT_FINISH
1:
    # hanoi.col @ hanoi.row @ manhan.at [char] | emit ;
    .word XT_HANOIDOTCOL, XT_FETCH, XT_HANOIDOTROW, XT_FETCH, XT_MANHANDOTAT, XT_DOLITERAL, 0x7C, XT_EMIT, XT_EXIT
END HANOIDOTMEND

# ================================================================================
# :~ hanoi.step \# ( n-dcol n-drow -- ) move the disk one place
# ================================================================================
NOCOLON "hanoi.step", HANOIDOTSTEP /* ( n-dcol n-drow -- ) move the disk one place */
    # manhan.lock
    .word XT_MANHANDOTLOCK
    # hanoi.here hanoi.hide hanoi.mend
    .word XT_HANOIDOTHERE, XT_HANOIDOTHIDE, XT_HANOIDOTMEND
    # hanoi.row +! hanoi.col +!
    .word XT_HANOIDOTROW, XT_PLUSSTORE, XT_HANOIDOTCOL, XT_PLUSSTORE
    # hanoi.here hanoi.show
    .word XT_HANOIDOTHERE, XT_HANOIDOTSHOW
    # manhan.unlock
    .word XT_MANHANDOTUNLOCK
    # hanoi.delay ms ;
    .word XT_HANOIDOTDELAY, XT_MS, XT_EXIT
END HANOIDOTSTEP

# ================================================================================
# :~ hanoi.rise \# ( -- ) lift the disk above the poles
# ================================================================================
NOCOLON "hanoi.rise", HANOIDOTRISE /* ( -- ) lift the disk above the poles */
    # begin hanoi.row @ hanoi.lift.y > while 0 -1 hanoi.step repeat ;
1:  .word XT_HANOIDOTROW, XT_FETCH, XT_HANOIDOTLIFTDOTY, XT_GREATER, XT_DOCONDBRANCH, 2f, XT_ZERO, XT_MINUSONE, XT_HANOIDOTSTEP, XT_DOBRANCH, 1b
2:  .word XT_EXIT
END HANOIDOTRISE

# ================================================================================
# :~ hanoi.fall \# ( u-row -- ) drop the disk to u-row
# ================================================================================
NOCOLON "hanoi.fall", HANOIDOTFALL /* ( u-row -- ) drop the disk to u-row */
    # begin dup hanoi.row @ > while 0 1 hanoi.step repeat drop ;
1:  .word XT_DUP, XT_HANOIDOTROW, XT_FETCH, XT_GREATER, XT_DOCONDBRANCH, 2f, XT_ZERO, XT_ONE, XT_HANOIDOTSTEP, XT_DOBRANCH, 1b
2:  .word XT_DROP, XT_EXIT
END HANOIDOTFALL

# ================================================================================
# :~ hanoi.slide \# ( u-col -- ) carry the disk across to u-col
# ================================================================================
NOCOLON "hanoi.slide", HANOIDOTSLIDE /* ( u-col -- ) carry the disk across to u-col */
    # begin dup hanoi.col @ <> while
1:  .word XT_DUP, XT_HANOIDOTCOL, XT_FETCH, XT_NOTEQUAL, XT_DOCONDBRANCH, 2f
        # dup hanoi.col @ > if 1 else -1 then 0 hanoi.step
        .word XT_DUP, XT_HANOIDOTCOL, XT_FETCH, XT_GREATER, XT_DOCONDBRANCH, 3f, XT_ONE, XT_DOBRANCH, 4f
3:      .word XT_MINUSONE
4:      .word XT_ZERO, XT_HANOIDOTSTEP
    # repeat
    .word XT_DOBRANCH, 1b
2:
    # drop ;
    .word XT_DROP, XT_EXIT
END HANOIDOTSLIDE

# ================================================================================
# :~ hanoi.lift \# ( u-peg -- ) take the top disk of a peg as the moving one
# ================================================================================
NOCOLON "hanoi.lift", HANOIDOTLIFT /* ( u-peg -- ) take the top disk of a peg as the moving one */
    # dup hanoi.pop hanoi.disk !
    .word XT_DUP, XT_HANOIDOTPOP, XT_HANOIDOTDISK, XT_STORE
    # dup hanoi.x hanoi.col !
    .word XT_DUP, XT_HANOIDOTX, XT_HANOIDOTCOL, XT_STORE
    # hanoi.height @ hanoi.y hanoi.row ! ;
    .word XT_HANOIDOTHEIGHT, XT_FETCH, XT_HANOIDOTY, XT_HANOIDOTROW, XT_STORE, XT_EXIT
END HANOIDOTLIFT

# ================================================================================
# :~ hanoi.drop \# ( u-peg -- ) carry the moving disk to a peg
# ================================================================================
NOCOLON "hanoi.drop", HANOIDOTDROP /* ( u-peg -- ) carry the moving disk to a peg */
    # dup hanoi.x hanoi.slide
    .word XT_DUP, XT_HANOIDOTX, XT_HANOIDOTSLIDE
    # dup hanoi.height @ hanoi.y hanoi.fall
    .word XT_DUP, XT_HANOIDOTHEIGHT, XT_FETCH, XT_HANOIDOTY, XT_HANOIDOTFALL
    # hanoi.disk @ swap hanoi.push ;
    .word XT_HANOIDOTDISK, XT_FETCH, XT_SWAP, XT_HANOIDOTPUSH, XT_EXIT
END HANOIDOTDROP

# ================================================================================
# :~ hanoi.move \# ( u-from u-to -- ) move one disk, animated
# ================================================================================
NOCOLON "hanoi.move", HANOIDOTMOVE /* ( u-from u-to -- ) move one disk, animated */
    # swap hanoi.lift hanoi.rise hanoi.drop ;
    .word XT_SWAP, XT_HANOIDOTLIFT, XT_HANOIDOTRISE, XT_HANOIDOTDROP, XT_EXIT
END HANOIDOTMOVE

# ================================================================================
# :~ hanoi.spare \# ( u-from u-to -- u-via ) the third peg
# ================================================================================
NOCOLON "hanoi.spare", HANOIDOTSPARE /* ( u-from u-to -- u-via ) the third peg */
    # + 3 swap - ;
    .word XT_PLUS, XT_DOLITERAL, 0x3, XT_SWAP, XT_MINUS, XT_EXIT
END HANOIDOTSPARE

# ================================================================================
# :~ hanoi.solve \# ( u-n u-from u-to -- ) move n disks
# ================================================================================
NOCOLON "hanoi.solve", HANOIDOTSOLVE /* ( u-n u-from u-to -- ) move n disks */
/*
   the return stack holds from and to; 4 items at most, for the recursion
*/
    # rot ?dup 0= if 2drop exit then \ ( from to n )
    .word XT_ROT, XT_QDUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_2DROP, XT_FINISH
1:
    # 1- -rot 2>r \ ( n-1 )
    .word XT_1MINUS, XT_MROT, XT_2TO_R
    # dup 2r@ drop 2r@ hanoi.spare recurse
    .word XT_DUP, XT_2R_FETCH, XT_DROP, XT_2R_FETCH, XT_HANOIDOTSPARE, XT_HANOIDOTSOLVE
    # 2r@ hanoi.move
    .word XT_2R_FETCH, XT_HANOIDOTMOVE
    # 2r> tuck hanoi.spare swap recurse ;
    .word XT_2R_FROM, XT_TUCK, XT_HANOIDOTSPARE, XT_SWAP, XT_HANOIDOTSOLVE, XT_EXIT
END HANOIDOTSOLVE

# ================================================================================
# :~ hanoi.place \# ( u-disk u-peg -- ) put a disk on a peg and draw it
# ================================================================================
NOCOLON "hanoi.place", HANOIDOTPLACE /* ( u-disk u-peg -- ) put a disk on a peg and draw it */
    # 2dup hanoi.push
    .word XT_2DUP, XT_HANOIDOTPUSH
    # dup hanoi.x swap hanoi.height @ 1- hanoi.y
    .word XT_DUP, XT_HANOIDOTX, XT_SWAP, XT_HANOIDOTHEIGHT, XT_FETCH, XT_1MINUS, XT_HANOIDOTY
    # hanoi.show ;
    .word XT_HANOIDOTSHOW, XT_EXIT
END HANOIDOTPLACE

# ================================================================================
# :~ hanoi.stack \# ( u-n -- ) n disks on peg 0
# ================================================================================
NOCOLON "hanoi.stack", HANOIDOTSTACK /* ( u-n -- ) n disks on peg 0 */
    # begin ?dup while dup 0 hanoi.place 1- repeat ;
1:  .word XT_QDUP, XT_DOCONDBRANCH, 2f, XT_DUP, XT_ZERO, XT_HANOIDOTPLACE, XT_1MINUS, XT_DOBRANCH, 1b
2:  .word XT_EXIT
END HANOIDOTSTACK

# ================================================================================
# :~ hanoi.setup \# ( u-n -- ) floor, poles and the disks
# ================================================================================
NOCOLON "hanoi.setup", HANOIDOTSETUP /* ( u-n -- ) floor, poles and the disks */
    # manhan.lock
    .word XT_MANHANDOTLOCK
    # hanoi.floor hanoi.poles
    .word XT_HANOIDOTFLOOR, XT_HANOIDOTPOLES
    # hanoi.heights 3 cells 0 fill
    .word XT_HANOIDOTHEIGHTS, XT_DOLITERAL, 0x3, XT_CELLS, XT_ZERO, XT_FILL
    # hanoi.stack
    .word XT_HANOIDOTSTACK
    # manhan.unlock ;
    .word XT_MANHANDOTUNLOCK, XT_EXIT
END HANOIDOTSETUP

# ================================================================================
# :~ hanoi.run \# ( u-n -- ) move n disks back and forth; never returns
# ================================================================================
NOCOLON "hanoi.run", HANOIDOTRUN /* ( u-n -- ) move n disks back and forth; never returns */
    # 1 max hanoi.max min
    .word XT_ONE, XT_MAX, XT_HANOIDOTMAX, XT_MIN
    # dup hanoi.setup
    .word XT_DUP, XT_HANOIDOTSETUP
    # begin
1:      # dup 0 2 hanoi.solve #1000 ms
        .word XT_DUP, XT_ZERO, XT_TWO, XT_HANOIDOTSOLVE, XT_DOLITERAL, 0x3E8, XT_MS
        # dup 2 0 hanoi.solve #1000 ms
        .word XT_DUP, XT_TWO, XT_ZERO, XT_HANOIDOTSOLVE, XT_DOLITERAL, 0x3E8, XT_MS
    # again ;
    .word XT_DOBRANCH, 1b, XT_EXIT
END HANOIDOTRUN

# the Mandelbrot: fixed point, 1.0 is mandel.one; one character is one point

# ================================================================================
# #4096 constant mandel.one
# ================================================================================
CONSTANT "mandel.one", MANDELDOTONE, 0x1000
END MANDELDOTONE
# ================================================================================
# #16384 constant mandel.limit
# ================================================================================
CONSTANT "mandel.limit", MANDELDOTLIMIT, 0x4000
END MANDELDOTLIMIT
# ================================================================================
# #30 constant mandel.depth
# ================================================================================
CONSTANT "mandel.depth", MANDELDOTDEPTH, 0x1E
END MANDELDOTDEPTH
# ================================================================================
# #79 constant mandel.cols
# ================================================================================
CONSTANT "mandel.cols", MANDELDOTCOLS, 0x4F
END MANDELDOTCOLS
# ================================================================================
# #32 constant mandel.rows
# ================================================================================
CONSTANT "mandel.rows", MANDELDOTROWS, 0x20
END MANDELDOTROWS
# ================================================================================
# #-9011 constant mandel.left
# ================================================================================
CONSTANT "mandel.left", MANDELDOTLEFT, 0xFFFFDCCD
END MANDELDOTLEFT
# ================================================================================
# #154 constant mandel.dx
# ================================================================================
CONSTANT "mandel.dx", MANDELDOTDX, 0x9A
END MANDELDOTDX
# ================================================================================
# #-4915 constant mandel.top
# ================================================================================
CONSTANT "mandel.top", MANDELDOTTOP, 0xFFFFECCD
END MANDELDOTTOP
# ================================================================================
# #308 constant mandel.dy
# ================================================================================
CONSTANT "mandel.dy", MANDELDOTDY, 0x134
END MANDELDOTDY
# ================================================================================
# #100 value mandel.pace
# ================================================================================
VALUE "mandel.pace", MANDELDOTPACE, 0x64
/*
   ms after each row; 0 to mandel.pace runs the Mandelbrot flat out, a pause
   a row (0 ms pauses once: common/ms-pause.md)
*/
END MANDELDOTPACE

# ================================================================================
# :~ mandel.x \# ( u-col -- n-x ) a column's real part, -2.2 to 0.77
# ================================================================================
NOCOLON "mandel.x", MANDELDOTX /* ( u-col -- n-x ) a column's real part, -2.2 to 0.77 */
    # mandel.dx * mandel.left + ;
    .word XT_MANDELDOTDX, XT_STAR, XT_MANDELDOTLEFT, XT_PLUS, XT_EXIT
END MANDELDOTX

# ================================================================================
# :~ mandel.y \# ( u-row -- n-y ) a row's imaginary part, -1.2 to 1.2
# ================================================================================
NOCOLON "mandel.y", MANDELDOTY /* ( u-row -- n-y ) a row's imaginary part, -1.2 to 1.2 */
    # mandel.dy * mandel.top + ;
    .word XT_MANDELDOTDY, XT_STAR, XT_MANDELDOTTOP, XT_PLUS, XT_EXIT
END MANDELDOTY

# ================================================================================
# variable mandel.cr
# ================================================================================
VARIABLE "mandel.cr", MANDELDOTCR
END MANDELDOTCR
# ================================================================================
# variable mandel.ci
# ================================================================================
VARIABLE "mandel.ci", MANDELDOTCI
END MANDELDOTCI
# ================================================================================
# variable mandel.zr
# ================================================================================
VARIABLE "mandel.zr", MANDELDOTZR
END MANDELDOTZR
# ================================================================================
# variable mandel.zi
# ================================================================================
VARIABLE "mandel.zi", MANDELDOTZI
END MANDELDOTZI

# ================================================================================
# :~ mandel.sq \# ( n-x -- n-sq ) a fixed point square
# ================================================================================
NOCOLON "mandel.sq", MANDELDOTSQ /* ( n-x -- n-sq ) a fixed point square */
    # dup mandel.one */ ;
    .word XT_DUP, XT_MANDELDOTONE, XT_STARSLASH, XT_EXIT
END MANDELDOTSQ

# ================================================================================
# :~ mandel.escaped? \# ( -- f-out ) is z out of the circle of radius 2
# ================================================================================
NOCOLON "mandel.escaped?", MANDELDOTESCAPEDQ /* ( -- f-out ) is z out of the circle of radius 2 */
    # mandel.zr @ mandel.sq mandel.zi @ mandel.sq + mandel.limit > ;
    .word XT_MANDELDOTZR, XT_FETCH, XT_MANDELDOTSQ, XT_MANDELDOTZI, XT_FETCH, XT_MANDELDOTSQ, XT_PLUS, XT_MANDELDOTLIMIT, XT_GREATER, XT_EXIT
END MANDELDOTESCAPEDQ

# ================================================================================
# :~ mandel.iterate \# ( -- ) z = z*z + c
# ================================================================================
NOCOLON "mandel.iterate", MANDELDOTITERATE /* ( -- ) z = z*z + c */
    # mandel.zr @ mandel.zi @ mandel.one */ 2* mandel.ci @ + \ ( zi' )
    .word XT_MANDELDOTZR, XT_FETCH, XT_MANDELDOTZI, XT_FETCH, XT_MANDELDOTONE, XT_STARSLASH, XT_2STAR, XT_MANDELDOTCI, XT_FETCH, XT_PLUS
    # mandel.zr @ mandel.sq mandel.zi @ mandel.sq - mandel.cr @ + \ ( zi' zr' )
    .word XT_MANDELDOTZR, XT_FETCH, XT_MANDELDOTSQ, XT_MANDELDOTZI, XT_FETCH, XT_MANDELDOTSQ, XT_MINUS, XT_MANDELDOTCR, XT_FETCH, XT_PLUS
    # mandel.zr ! mandel.zi ! ;
    .word XT_MANDELDOTZR, XT_STORE, XT_MANDELDOTZI, XT_STORE, XT_EXIT
END MANDELDOTITERATE

# ================================================================================
# :~ mandel.start \# ( n-x n-y -- ) c is the point, z is 0
# ================================================================================
NOCOLON "mandel.start", MANDELDOTSTART /* ( n-x n-y -- ) c is the point, z is 0 */
    # mandel.ci ! mandel.cr ! 0 mandel.zr ! 0 mandel.zi ! ;
    .word XT_MANDELDOTCI, XT_STORE, XT_MANDELDOTCR, XT_STORE, XT_ZERO, XT_MANDELDOTZR, XT_STORE, XT_ZERO, XT_MANDELDOTZI, XT_STORE, XT_EXIT
END MANDELDOTSTART

# =======================================================================================
# :~ mandel.count \# ( n-x n-y -- u-n ) iterations before z escapes, at most mandel.depth
# =======================================================================================
NOCOLON "mandel.count", MANDELDOTCOUNT /* ( n-x n-y -- u-n ) iterations before z escapes, at most mandel.depth */
    # mandel.start
    .word XT_MANDELDOTSTART
    # 0 begin dup mandel.depth < while
    .word XT_ZERO
1:  .word XT_DUP, XT_MANDELDOTDEPTH, XT_LESS, XT_DOCONDBRANCH, 2f
        # mandel.escaped? if exit then
        .word XT_MANDELDOTESCAPEDQ, XT_DOCONDBRANCH, 3f, XT_FINISH
3:
        # mandel.iterate 1+
        .word XT_MANDELDOTITERATE, XT_1PLUS
    # repeat ;
    .word XT_DOBRANCH, 1b
2:  .word XT_EXIT
END MANDELDOTCOUNT

# ================================================================================
# variable mandel.shift
# ================================================================================
VARIABLE "mandel.shift", MANDELDOTSHIFT
END MANDELDOTSHIFT
# ================================================================================
# variable mandel.last
# ================================================================================
VARIABLE "mandel.last", MANDELDOTLAST
END MANDELDOTLAST

# ================================================================================
# :~ mandel.colour \# ( u-n -- u-colour ) black inside the set, 1 to 7 outside
# ================================================================================
NOCOLON "mandel.colour", MANDELDOTCOLOUR /* ( u-n -- u-colour ) black inside the set, 1 to 7 outside */
    # dup mandel.depth = if drop 0 exit then
    .word XT_DUP, XT_MANDELDOTDEPTH, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_ZERO, XT_FINISH
1:
    # mandel.shift @ + 7 mod 1+ ;
    .word XT_MANDELDOTSHIFT, XT_FETCH, XT_PLUS, XT_DOLITERAL, 0x7, XT_MOD, XT_1PLUS, XT_EXIT
END MANDELDOTCOLOUR

# ================================================================================
# :~ mandel.paint \# ( u-colour -- ) one point
# ================================================================================
NOCOLON "mandel.paint", MANDELDOTPAINT /* ( u-colour -- ) one point */
/*
   a colour sequence only when the colour changes
*/
    # dup mandel.last @ <> if
    .word XT_DUP, XT_MANDELDOTLAST, XT_FETCH, XT_NOTEQUAL, XT_DOCONDBRANCH, 1f
        # dup manhan.bg dup mandel.last !
        .word XT_DUP, XT_MANHANDOTBG, XT_DUP, XT_MANDELDOTLAST, XT_STORE
    # then
1:  # drop space ;
    .word XT_DROP, XT_SPACE, XT_EXIT
END MANDELDOTPAINT

# ================================================================================
# #20 nvariable mandel.buf
# ================================================================================
NVARIABLE "mandel.buf", MANDELDOTBUF, 20
/*
   a row is worked out first, then sent: on hart 1 the sum needs no lock
*/
END MANDELDOTBUF

# ================================================================================
# :~ mandel.calc \# ( n-y -- ) a row's colours into mandel.buf, one byte a point
# ================================================================================
NOCOLON "mandel.calc", MANDELDOTCALC /* ( n-y -- ) a row's colours into mandel.buf, one byte a point */
    # mandel.cols 0 ?do
    .word XT_MANDELDOTCOLS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
        # i mandel.x over mandel.count mandel.colour
        .word XT_I, XT_MANDELDOTX, XT_OVER, XT_MANDELDOTCOUNT, XT_MANDELDOTCOLOUR
        # mandel.buf i + c!
        .word XT_MANDELDOTBUF, XT_I, XT_PLUS, XT_CSTORE
    # loop
    .word XT_DOLOOP, 2b
1:
    # drop ;
    .word XT_DROP, XT_EXIT
END MANDELDOTCALC

# ================================================================================
# :~ mandel.send \# ( -- ) the row in mandel.buf, then cr
# ================================================================================
NOCOLON "mandel.send", MANDELDOTSEND /* ( -- ) the row in mandel.buf, then cr */
    # -1 mandel.last !
    .word XT_MINUSONE, XT_MANDELDOTLAST, XT_STORE
    # mandel.cols 0 ?do mandel.buf i + c@ mandel.paint loop
    .word XT_MANDELDOTCOLS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_MANDELDOTBUF, XT_I, XT_PLUS, XT_CFETCH, XT_MANDELDOTPAINT, XT_DOLOOP, 2b
1:
    # manhan.normal cr ;
    .word XT_MANHANDOTNORMAL, XT_CR, XT_EXIT
END MANDELDOTSEND

# ================================================================================
# :~ manhan.divider \# ( -- ) the line between the halves
# ================================================================================
NOCOLON "manhan.divider", MANHANDOTDIVIDER /* ( -- ) the line between the halves */
    # manhan.bottom 0 ?do
    .word XT_MANHANDOTBOTTOM, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
        # manhan.split 1- i manhan.at [char] | manhan.emit
        .word XT_MANHANDOTSPLIT, XT_1MINUS, XT_I, XT_MANHANDOTAT, XT_DOLITERAL, 0x7C, XT_MANHANDOTEMIT
    # loop ;
    .word XT_DOLOOP, 2b
1:  .word XT_EXIT
END MANHANDOTDIVIDER

# task 1

# ================================================================================
# : manhan.hanoi \# ( -- ) Hanoi, run as task 1
# ================================================================================
COLON "manhan.hanoi", MANHANDOTHANOI /* ( -- ) Hanoi, run as task 1 */
/*
   named, not :~, so show.tasks can show it
*/
    # ['] manhan.emit to emit manhan.disks hanoi.run ;
    .word XT_DOXLITERAL, XT_MANHANDOTEMIT, XT_DOTO, XT_EMIT, XT_MANHANDOTDISKS, XT_HANOIDOTRUN, XT_EXIT
END MANHANDOTHANOI

# task 2: each row starts at the bottom of its box, where its cr scrolls
# the box only

# ================================================================================
# :~ manhan.mandel.box \# ( -- ) margins and rows of the Mandelbrot
# ================================================================================
NOCOLON "manhan.mandel.box", MANHANDOTMANDELDOTBOX /* ( -- ) margins and rows of the Mandelbrot */
    # 1 manhan.split 1- manhan.margins
    .word XT_ONE, XT_MANHANDOTSPLIT, XT_1MINUS, XT_MANHANDOTMARGINS
    # manhan.mandel.top manhan.bottom manhan.region ;
    .word XT_MANHANDOTMANDELDOTTOP, XT_MANHANDOTBOTTOM, XT_MANHANDOTREGION, XT_EXIT
END MANHANDOTMANDELDOTBOX

# ================================================================================
# :~ manhan.pass \# ( -- ) the Mandelbrot, top to bottom, once, while manhan.run
# ================================================================================
NOCOLON "manhan.pass", MANHANDOTPASS /* ( -- ) the Mandelbrot, top to bottom, once, while manhan.run */
    # mandel.rows 0 ?do
    .word XT_MANDELDOTROWS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
        # manhan.run @ 0= if leave then
        .word XT_MANHANDOTRUN, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_UNLOOP, XT_DOBRANCH, 1f
3:
        # i mandel.y mandel.calc
        .word XT_I, XT_MANDELDOTY, XT_MANDELDOTCALC
        # manhan.lock
        .word XT_MANHANDOTLOCK
        # manhan.mandel.box
        .word XT_MANHANDOTMANDELDOTBOX
        # 0 manhan.bottom 1- manhan.at
        .word XT_ZERO, XT_MANHANDOTBOTTOM, XT_1MINUS, XT_MANHANDOTAT
        # mandel.send
        .word XT_MANDELDOTSEND
        # manhan.unlock
        .word XT_MANHANDOTUNLOCK
        # mandel.pace ms
        .word XT_MANDELDOTPACE, XT_MS
    # loop ;
    .word XT_DOLOOP, 2b
1:  .word XT_EXIT
END MANHANDOTPASS

# ================================================================================
# : manhan.mandel \# ( -- ) the Mandelbrot, run as task 2 or on hart 1
# ================================================================================
COLON "manhan.mandel", MANHANDOTMANDEL /* ( -- ) the Mandelbrot, run as task 2 or on hart 1 */
/*
   named, not :~, so show.tasks can show it
*/
    # ['] manhan.emit to emit
    .word XT_DOXLITERAL, XT_MANHANDOTEMIT, XT_DOTO, XT_EMIT
    # 0 mandel.shift !
    .word XT_ZERO, XT_MANDELDOTSHIFT, XT_STORE
    # begin manhan.run @ while
1:  .word XT_MANHANDOTRUN, XT_FETCH, XT_DOCONDBRANCH, 2f
        # manhan.pass
        .word XT_MANHANDOTPASS
        # 1 mandel.shift +!
        .word XT_ONE, XT_MANDELDOTSHIFT, XT_PLUSSTORE
    # repeat ;
    .word XT_DOBRANCH, 1b
2:  .word XT_EXIT
END MANHANDOTMANDEL

# ================================================================================
# :~ manhan.op.box \# ( -- ) margins and rows of the operator
# ================================================================================
NOCOLON "manhan.op.box", MANHANDOTOPDOTBOX /* ( -- ) margins and rows of the operator */
    # manhan.op.left manhan.width manhan.margins
    .word XT_MANHANDOTOPDOTLEFT, XT_MANHANDOTWIDTH, XT_MANHANDOTMARGINS
    # 1 manhan.bottom manhan.region ;
    .word XT_ONE, XT_MANHANDOTBOTTOM, XT_MANHANDOTREGION, XT_EXIT
END MANHANDOTOPDOTBOX

# ================================================================================
# :~ manhan.op.cr \# ( -- ) back to the box's first column
# ================================================================================
NOCOLON "manhan.op.cr", MANHANDOTOPDOTCR /* ( -- ) back to the box's first column */
    # manhan.op.left manhan.op.col ! ;
    .word XT_MANHANDOTOPDOTLEFT, XT_MANHANDOTOPDOTCOL, XT_STORE, XT_EXIT
END MANHANDOTOPDOTCR

# ================================================================================
# :~ manhan.op.lf \# ( -- ) down a line, scrolling the box at the bottom
# ================================================================================
NOCOLON "manhan.op.lf", MANHANDOTOPDOTLF /* ( -- ) down a line, scrolling the box at the bottom */
/*
   on the bottom row a line feed scrolls the box: send one there
*/
    # manhan.op.row @ manhan.bottom < if 1 manhan.op.row +! exit then
    .word XT_MANHANDOTOPDOTROW, XT_FETCH, XT_MANHANDOTBOTTOM, XT_LESS, XT_DOCONDBRANCH, 1f, XT_ONE, XT_MANHANDOTOPDOTROW, XT_PLUSSTORE, XT_FINISH
1:
    # manhan.op.box manhan.op.place #10 manhan.emit ;
    .word XT_MANHANDOTOPDOTBOX, XT_MANHANDOTOPDOTPLACE, XT_DOLITERAL, 0xA, XT_MANHANDOTEMIT, XT_EXIT
END MANHANDOTOPDOTLF

# ================================================================================
# :~ manhan.op.bs \# ( -- ) back a column, not past the box's first
# ================================================================================
NOCOLON "manhan.op.bs", MANHANDOTOPDOTBS /* ( -- ) back a column, not past the box's first */
    # manhan.op.col @ manhan.op.left > if -1 manhan.op.col +! then ;
    .word XT_MANHANDOTOPDOTCOL, XT_FETCH, XT_MANHANDOTOPDOTLEFT, XT_GREATER, XT_DOCONDBRANCH, 1f, XT_MINUSONE, XT_MANHANDOTOPDOTCOL, XT_PLUSSTORE
1:  .word XT_EXIT
END MANHANDOTOPDOTBS

# ================================================================================
# :~ manhan.op.char \# ( c-char -- ) one character at the operator's place
# ================================================================================
NOCOLON "manhan.op.char", MANHANDOTOPDOTCHAR /* ( c-char -- ) one character at the operator's place */
    # manhan.op.col @ manhan.width > if manhan.op.cr manhan.op.lf then
    .word XT_MANHANDOTOPDOTCOL, XT_FETCH, XT_MANHANDOTWIDTH, XT_GREATER, XT_DOCONDBRANCH, 1f, XT_MANHANDOTOPDOTCR, XT_MANHANDOTOPDOTLF
1:
    # manhan.op.box manhan.op.place manhan.emit
    .word XT_MANHANDOTOPDOTBOX, XT_MANHANDOTOPDOTPLACE, XT_MANHANDOTEMIT
    # 1 manhan.op.col +! ;
    .word XT_ONE, XT_MANHANDOTOPDOTCOL, XT_PLUSSTORE, XT_EXIT
END MANHANDOTOPDOTCHAR

# ================================================================================
# :~ manhan.op.emit \# ( c-char -- ) the operator's emit: the right half
# ================================================================================
NOCOLON "manhan.op.emit", MANHANDOTOPDOTEMIT /* ( c-char -- ) the operator's emit: the right half */
    # pause
    .word XT_PAUSE
    # manhan.lock
    .word XT_MANHANDOTLOCK
    # case
        # #10 of manhan.op.lf endof
        .word XT_DOLITERAL, 0xA, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_MANHANDOTOPDOTLF, XT_DOBRANCH, 2f
1:
        # #13 of manhan.op.cr endof
        .word XT_DOLITERAL, 0xD, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_MANHANDOTOPDOTCR, XT_DOBRANCH, 2f
3:
        # 8 of manhan.op.bs endof
        .word XT_DOLITERAL, 0x8, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DROP, XT_MANHANDOTOPDOTBS, XT_DOBRANCH, 2f
4:
        # dup manhan.op.char
        .word XT_DUP, XT_MANHANDOTOPDOTCHAR
    # endcase
    .word XT_DROP
2:
    # manhan.unlock ;
    .word XT_MANHANDOTUNLOCK, XT_EXIT
END MANHANDOTOPDOTEMIT

# clear: blanks the operator's box only; ESC [ 2 J would clear the whole
# screen, margins or not

# ================================================================================
# :~ manhan.erase \# ( u-n -- ) blank n characters from the cursor: ECH
# ================================================================================
NOCOLON "manhan.erase", MANHANDOTERASE /* ( u-n -- ) blank n characters from the cursor: ECH */
    # manhan.csi manhan.n [char] X manhan.emit ;
    .word XT_MANHANDOTCSI, XT_MANHANDOTN, XT_DOLITERAL, 0x58, XT_MANHANDOTEMIT, XT_EXIT
END MANHANDOTERASE

# ================================================================================
# :~ manhan.op.blank \# ( -- ) blank the operator's box, row by row
# ================================================================================
NOCOLON "manhan.op.blank", MANHANDOTOPDOTBLANK /* ( -- ) blank the operator's box, row by row */
    # manhan.bottom 0 ?do
    .word XT_MANHANDOTBOTTOM, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
        # manhan.op.left 1- i manhan.at
        .word XT_MANHANDOTOPDOTLEFT, XT_1MINUS, XT_I, XT_MANHANDOTAT
        # manhan.width manhan.op.left - 1+ manhan.erase
        .word XT_MANHANDOTWIDTH, XT_MANHANDOTOPDOTLEFT, XT_MINUS, XT_1PLUS, XT_MANHANDOTERASE
    # loop ;
    .word XT_DOLOOP, 2b
1:  .word XT_EXIT
END MANHANDOTOPDOTBLANK

# ================================================================================
# :~ manhan.op.on? \# ( -- f-on ) is the running task's emit manhan.op.emit
# ================================================================================
NOCOLON "manhan.op.on?", MANHANDOTOPDOTONQ /* ( -- f-on ) is the running task's emit manhan.op.emit */
    # ['] emit >body @ Udefer@ ['] manhan.op.emit = ;
    .word XT_DOXLITERAL, XT_EMIT, XT_TO_BODY, XT_FETCH, XT_UDEFER_FETCH, XT_DOXLITERAL, XT_MANHANDOTOPDOTEMIT, XT_EQUAL, XT_EXIT
END MANHANDOTOPDOTONQ

# ================================================================================
# : clear \# ( -- ) clear the right half under manhan, else the whole screen
# ================================================================================
COLON "clear", CLEAR /* ( -- ) clear the right half under manhan, else the whole screen */
    # manhan.lock
    .word XT_MANHANDOTLOCK
    # manhan.op.on? if
    .word XT_MANHANDOTOPDOTONQ, XT_DOCONDBRANCH, 1f
        # manhan.op.blank manhan.op.cr 1 manhan.op.row !
        .word XT_MANHANDOTOPDOTBLANK, XT_MANHANDOTOPDOTCR, XT_ONE, XT_MANHANDOTOPDOTROW, XT_STORE
    # else
    .word XT_DOBRANCH, 2f
1:
        # manhan.page
        .word XT_MANHANDOTPAGE
    # then
2:  # manhan.unlock ;
    .word XT_MANHANDOTUNLOCK, XT_EXIT
END CLEAR

# start and stop, run by the operator

# =================================================================================
# :~ manhan.screen \# ( -- ) clear, margins on, cursor off and a block, the divider
# =================================================================================
NOCOLON "manhan.screen", MANHANDOTSCREEN /* ( -- ) clear, margins on, cursor off and a block, the divider */
    # manhan.page manhan.margins.on
    .word XT_MANHANDOTPAGE, XT_MANHANDOTMARGINSDOTON
    # manhan.cursor.off 2 manhan.cursor.shape
    .word XT_MANHANDOTCURSORDOTOFF, XT_TWO, XT_MANHANDOTCURSORDOTSHAPE
    # manhan.divider ;
    .word XT_MANHANDOTDIVIDER, XT_EXIT
END MANHANDOTSCREEN

# ======================================================================================
# :~ manhan.begin \# ( -- ) the screen and the operator's box, before the drawing starts
# ======================================================================================
NOCOLON "manhan.begin", MANHANDOTBEGIN /* ( -- ) the screen and the operator's box, before the drawing starts */
    # single
    .word XT_SINGLE
    # manhan.screen
    .word XT_MANHANDOTSCREEN
    # manhan.op.cr manhan.bottom manhan.op.row !
    .word XT_MANHANDOTOPDOTCR, XT_MANHANDOTBOTTOM, XT_MANHANDOTOPDOTROW, XT_STORE
    # true manhan.run ! ;
    .word XT_TRUE, XT_MANHANDOTRUN, XT_STORE, XT_EXIT
END MANHANDOTBEGIN

# ================================================================================
# :~ manhan.task1 \# ( -- ) Hanoi as task 1
# ================================================================================
NOCOLON "manhan.task1", MANHANDOTTASK1 /* ( -- ) Hanoi as task 1 */
    # ['] manhan.hanoi 1 task!
    .word XT_DOXLITERAL, XT_MANHANDOTHANOI, XT_ONE, XT_TASKBANG
    # 1 +task ;
    .word XT_ONE, XT_PLUSTASK, XT_EXIT
END MANHANDOTTASK1

# ================================================================================
# :~ manhan.end \# ( -- ) the drawing runs, the prompt goes on the right
# ================================================================================
NOCOLON "manhan.end", MANHANDOTEND /* ( -- ) the drawing runs, the prompt goes on the right */
    # multi
    .word XT_MULTI
    # ['] manhan.op.emit to emit ;
    .word XT_DOXLITERAL, XT_MANHANDOTOPDOTEMIT, XT_DOTO, XT_EMIT, XT_EXIT
END MANHANDOTEND

# ================================================================================
# :~ manhan.finish \# ( -- ) the prompt gets the whole screen back
# ================================================================================
NOCOLON "manhan.finish", MANHANDOTFINISH /* ( -- ) the prompt gets the whole screen back */
    # ['] serial-emit-pause to emit
    .word XT_DOXLITERAL, XT_SERIAL_EMIT_PAUSE, XT_DOTO, XT_EMIT
    # manhan.margins.off manhan.region.off
    .word XT_MANHANDOTMARGINSDOTOFF, XT_MANHANDOTREGIONDOTOFF
    # 0 manhan.cursor.shape manhan.cursor.on
    .word XT_ZERO, XT_MANHANDOTCURSORDOTSHAPE, XT_MANHANDOTCURSORDOTON
    # manhan.page ;
    .word XT_MANHANDOTPAGE, XT_EXIT
END MANHANDOTFINISH

# ================================================================================
# :~ manhan.task2 \# ( -- ) the Mandelbrot as task 2
# ================================================================================
NOCOLON "manhan.task2", MANHANDOTTASK2 /* ( -- ) the Mandelbrot as task 2 */
    # ['] manhan.mandel 2 task!
    .word XT_DOXLITERAL, XT_MANHANDOTMANDEL, XT_TWO, XT_TASKBANG
    # 2 +task ;
    .word XT_TWO, XT_PLUSTASK, XT_EXIT
END MANHANDOTTASK2

# ===================================================================================
# : manhan \# ( -- ) Hanoi and a Mandelbrot on the left half, the prompt on the right
# ===================================================================================
COLON "manhan", MANHAN /* ( -- ) Hanoi and a Mandelbrot on the left half, the prompt on the right */
    # manhan.begin
    .word XT_MANHANDOTBEGIN
    # manhan.task1
    .word XT_MANHANDOTTASK1
    # manhan.task2
    .word XT_MANHANDOTTASK2
    # manhan.end ;
    .word XT_MANHANDOTEND, XT_EXIT
END MANHAN

# ================================================================================
# : manhan.stop \# ( -- ) stop manhan, the prompt gets the whole screen back
# ================================================================================
COLON "manhan.stop", MANHANDOTSTOP /* ( -- ) stop manhan, the prompt gets the whole screen back */
    # single
    .word XT_SINGLE
    # false manhan.run !
    .word XT_FALSE, XT_MANHANDOTRUN, XT_STORE
    # 1 -task
    .word XT_ONE, XT_MINUSTASK
    # 2 -task
    .word XT_TWO, XT_MINUSTASK
    # manhan.finish ;
    .word XT_MANHANDOTFINISH, XT_EXIT
END MANHANDOTSTOP

.if HARTN > 1

# manhan2: the Mandelbrot on hart 1; Hanoi as task 1 and the prompt on hart 0

# ====================================================================================
# :~ manhan.hart \# ( -- ) Forth on hart 1, unless it runs already (from boot it does)
# ====================================================================================
NOCOLON "manhan.hart", MANHANDOTHART /* ( -- ) Forth on hart 1, unless it runs already (from boot it does) */
    # 1 hart.forth? 0= if 1 hart.start then ;
    .word XT_ONE, XT_HARTDOTFORTHQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_ONE, XT_HARTDOTSTART
1:  .word XT_EXIT
END MANHANDOTHART

# ================================================================================
# :~ manhan.none \# ( -- ) for hart.call: back at once
# ================================================================================
NOCOLON "manhan.none", MANHANDOTNONE /* ( -- ) for hart.call: back at once */
    # ;
    .word XT_EXIT
END MANHANDOTNONE

# ================================================================================
# : manhan2 \# ( -- ) as manhan, and hart 1 ready to take the Mandelbrot over
# ================================================================================
COLON "manhan2", MANHAN2 /* ( -- ) as manhan, and hart 1 ready to take the Mandelbrot over */
/*
   hart 1 is stopped (-hart, after multi) before it has the job, so only
   task 2 draws; 2 -task 1 +hart moves the Mandelbrot to hart 1, 1 -hart
   2 +task back. Both run manhan.mandel on the same variables, one at a time.
*/
    # manhan.begin
    .word XT_MANHANDOTBEGIN
    # manhan.hart
    .word XT_MANHANDOTHART
    # manhan.task1
    .word XT_MANHANDOTTASK1
    # manhan.task2
    .word XT_MANHANDOTTASK2
    # manhan.end
    .word XT_MANHANDOTEND
    # 1 -hart
    .word XT_ONE, XT_MINUSHART
    # ['] manhan.mandel 1 hart.send ;
    .word XT_DOXLITERAL, XT_MANHANDOTMANDEL, XT_ONE, XT_HARTDOTSEND, XT_EXIT
END MANHAN2

# =================================================================================
# : manhan2.stop \# ( -- ) stop manhan2 or manhan3, the prompt gets the screen back
# =================================================================================
COLON "manhan2.stop", MANHAN2DOTSTOP /* ( -- ) stop manhan2 or manhan3, the prompt gets the screen back */
/*
   +hart lets hart 1 see manhan.run is off; hart.call returns once it has
   left manhan.mandel
*/
    # false manhan.run !
    .word XT_FALSE, XT_MANHANDOTRUN, XT_STORE
    # hart.unpark
    .word XT_HARTDOTUNPARK
    # 2 -task
    .word XT_TWO, XT_MINUSTASK
    # 1 +hart
    .word XT_ONE, XT_PLUSHART
    # ['] manhan.none 1 hart.call
    .word XT_DOXLITERAL, XT_MANHANDOTNONE, XT_ONE, XT_HARTDOTCALL
    # single
    .word XT_SINGLE
    # 1 -task
    .word XT_ONE, XT_MINUSTASK
    # manhan.finish ;
    .word XT_MANHANDOTFINISH, XT_EXIT
END MANHAN2DOTSTOP

# manhan3: the demo played, a step at a time (rv/mcu/qemu/play.md)

# ================================================================================
# #80 constant manhan.key.ms
# ================================================================================
CONSTANT "manhan.key.ms", MANHANDOTKEYDOTMS, 0x50
END MANHANDOTKEYDOTMS

# ======================================================================================
# :~ manhan.label \# ( s-text u-row -- ) a zone's label at column 1 of row u-row, from 1
# ======================================================================================
NOCOLON "manhan.label", MANHANDOTLABEL /* ( s-text u-row -- ) a zone's label at column 1 of row u-row, from 1 */
    # manhan.lock
    .word XT_MANHANDOTLOCK
    # 0 swap 1- manhan.at
    .word XT_ZERO, XT_SWAP, XT_1MINUS, XT_MANHANDOTAT
    # bounds ?do i c@ manhan.emit loop
    .word XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_I, XT_CFETCH, XT_MANHANDOTEMIT, XT_DOLOOP, 2b
1:
    # manhan.unlock ;
    .word XT_MANHANDOTUNLOCK, XT_EXIT
END MANHANDOTLABEL

# ================================================================================
# :~ manhan.labels \# ( -- ) the labels of the two zones on the left
# ================================================================================
NOCOLON "manhan.labels", MANHANDOTLABELS /* ( -- ) the labels of the two zones on the left */
    # s" task 1: Hanoi" 1 manhan.label
    STRING "task 1: Hanoi"
    .word XT_ONE, XT_MANHANDOTLABEL
    # s" task 2 or hart 1: Mandelbrot" manhan.mandel.top 1- manhan.label ;
    STRING "task 2 or hart 1: Mandelbrot"
    .word XT_MANHANDOTMANDELDOTTOP, XT_1MINUS, XT_MANHANDOTLABEL, XT_EXIT
END MANHANDOTLABELS

# ================================================================================
# :~ manhan.typed \# ( s-line -- ) a line typed out, a key every manhan.key.ms
# ================================================================================
NOCOLON "manhan.typed", MANHANDOTTYPED /* ( s-line -- ) a line typed out, a key every manhan.key.ms */
    # bounds ?do i c@ emit manhan.key.ms ms loop ;
    .word XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_I, XT_CFETCH, XT_EMIT, XT_MANHANDOTKEYDOTMS, XT_MS, XT_DOLOOP, 2b
1:  .word XT_EXIT
END MANHANDOTTYPED

# ================================================================================
# :~ manhan.say \# ( s-line -- ) type a line at the prompt, then run it
# ================================================================================
NOCOLON "manhan.say", MANHANDOTSAY /* ( s-line -- ) type a line at the prompt, then run it */
/*
   a throw is shown and the play goes on
*/
    # ." > " 2dup manhan.typed cr
    STRING "> "
    .word XT_TYPE, XT_2DUP, XT_MANHANDOTTYPED, XT_CR
    # ['] evaluate catch ?dup if ." error " . cr exit then
    .word XT_DOXLITERAL, XT_EVALUATE, XT_CATCH, XT_QDUP, XT_DOCONDBRANCH, 1f
    STRING "error "
    .word XT_TYPE, XT_DOT, XT_CR, XT_FINISH
1:
    # ."  ok" cr ;
    STRING " ok"
    .word XT_TYPE, XT_CR, XT_EXIT
END MANHANDOTSAY

# ================================================================================
# :~ manhan.act1 \# ( -- ) the start: only the operator runs
# ================================================================================
NOCOLON "manhan.act1", MANHANDOTACT1 /* ( -- ) the start: only the operator runs */
    # s" show +" manhan.say
    STRING "show +"
    .word XT_MANHANDOTSAY
    # s" #1000 ms" manhan.say
    STRING "#1000 ms"
    .word XT_MANHANDOTSAY
    # s" show.tasks" manhan.say
    STRING "show.tasks"
    .word XT_MANHANDOTSAY
    # s" #1000 ms" manhan.say ;
    STRING "#1000 ms"
    .word XT_MANHANDOTSAY, XT_EXIT
END MANHANDOTACT1

# ================================================================================
# :~ manhan.act2 \# ( -- ) Hanoi, then the Mandelbrot, as tasks on hart 0
# ================================================================================
NOCOLON "manhan.act2", MANHANDOTACT2 /* ( -- ) Hanoi, then the Mandelbrot, as tasks on hart 0 */
    # s" 1 +task" manhan.say
    STRING "1 +task"
    .word XT_MANHANDOTSAY
    # s" #2000 ms" manhan.say
    STRING "#2000 ms"
    .word XT_MANHANDOTSAY
    # s" show +" manhan.say
    STRING "show +"
    .word XT_MANHANDOTSAY
    # s" #1000 ms" manhan.say
    STRING "#1000 ms"
    .word XT_MANHANDOTSAY
    # s" 2 +task" manhan.say
    STRING "2 +task"
    .word XT_MANHANDOTSAY
    # s" #2000 ms" manhan.say
    STRING "#2000 ms"
    .word XT_MANHANDOTSAY
    # s" show +" manhan.say ;
    STRING "show +"
    .word XT_MANHANDOTSAY, XT_EXIT
END MANHANDOTACT2

# ================================================================================
# :~ manhan.act3 \# ( -- ) the Mandelbrot flat out: hart 0 is shared
# ================================================================================
NOCOLON "manhan.act3", MANHANDOTACT3 /* ( -- ) the Mandelbrot flat out: hart 0 is shared */
    # s" 0 to mandel.pace" manhan.say
    STRING "0 to mandel.pace"
    .word XT_MANHANDOTSAY
    # s" show +" manhan.say ;
    STRING "show +"
    .word XT_MANHANDOTSAY, XT_EXIT
END MANHANDOTACT3

# ================================================================================
# :~ manhan.act4 \# ( -- ) the Mandelbrot moves to hart 1
# ================================================================================
NOCOLON "manhan.act4", MANHANDOTACT4 /* ( -- ) the Mandelbrot moves to hart 1 */
    # s" 2 -task" manhan.say
    STRING "2 -task"
    .word XT_MANHANDOTSAY
    # s" #1000 ms" manhan.say
    STRING "#1000 ms"
    .word XT_MANHANDOTSAY
    # s" show.tasks" manhan.say
    STRING "show.tasks"
    .word XT_MANHANDOTSAY
    # s" ' manhan.mandel 1 hart.send  hart.unpark  1 +hart" manhan.say
    STRING "' manhan.mandel 1 hart.send  hart.unpark  1 +hart"
    .word XT_MANHANDOTSAY
    # s" show -" manhan.say
    STRING "show -"
    .word XT_MANHANDOTSAY
    # s" show -" manhan.say
    STRING "show -"
    .word XT_MANHANDOTSAY
    # s" show -" manhan.say
    STRING "show -"
    .word XT_MANHANDOTSAY
    # s" show -" manhan.say
    STRING "show -"
    .word XT_MANHANDOTSAY
    # s" show -" manhan.say
    STRING "show -"
    .word XT_MANHANDOTSAY
    # s" show.tasks" manhan.say ;
    STRING "show.tasks"
    .word XT_MANHANDOTSAY, XT_EXIT
END MANHANDOTACT4

# =======================================================================================
# :~ manhan.ready3 \# ( -- ) three zones, tasks 1 and 2 loaded, hart 1 stopped and parked
# =======================================================================================
NOCOLON "manhan.ready3", MANHANDOTREADY3 /* ( -- ) three zones, tasks 1 and 2 loaded, hart 1 stopped and parked */
    # manhan.begin
    .word XT_MANHANDOTBEGIN
    # #100 to mandel.pace
    .word XT_DOLITERAL, 0x64, XT_DOTO, XT_MANDELDOTPACE
    # manhan.labels
    .word XT_MANHANDOTLABELS
    # ['] manhan.hanoi 1 task!
    .word XT_DOXLITERAL, XT_MANHANDOTHANOI, XT_ONE, XT_TASKBANG
    # ['] manhan.mandel 2 task!
    .word XT_DOXLITERAL, XT_MANHANDOTMANDEL, XT_TWO, XT_TASKBANG
    # manhan.hart
    .word XT_MANHANDOTHART
    # manhan.end
    .word XT_MANHANDOTEND
    # 1 -hart
    .word XT_ONE, XT_MINUSHART
    # hart.park ;
    .word XT_HARTDOTPARK, XT_EXIT
END MANHANDOTREADY3

# ====================================================================================
# : manhan3 \# ( -- ) the manhan2 demo, a step at a time, played; manhan2.stop ends it
# ====================================================================================
COLON "manhan3", MANHAN3 /* ( -- ) the manhan2 demo, a step at a time, played; manhan2.stop ends it */
    # manhan.ready3
    .word XT_MANHANDOTREADY3
    # ." task 0: the operator" cr
    STRING "task 0: the operator"
    .word XT_TYPE, XT_CR
    # manhan.act1 manhan.act2 manhan.act3 manhan.act4 ;
    .word XT_MANHANDOTACT1, XT_MANHANDOTACT2, XT_MANHANDOTACT3, XT_MANHANDOTACT4, XT_EXIT
END MANHAN3
.endif
