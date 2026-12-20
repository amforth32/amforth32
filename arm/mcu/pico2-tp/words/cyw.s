# transpiling lib/pico2/cyw-tp.frt on 2026/12/19 21:07:18

# cyw-tp.frt: lib/pico2/cyw.frt made transpilable (common/way.md): one defining
# word per line (the transpiler takes the first only), and each variable + allot
# buffer written as an nvariable of the same size (the transpiler drops allot).
# led-task renamed cyw.led-task: the core has its own led-task, and the build
# cannot hold two words of one name. No other change.
#
# SPDX-License-Identifier: GPL-3.0-only
# CYW43439 (Wi-Fi / BT chip of the Pico 2 W), all layers above the bit
# layer (words/cyw-spi.s in the Pico 2 targets: cyw.wl.pins cyw.wl.on
# cyw.wl.off cyw.spi.tx cyw.spi.rx). Same source for RISC-V and Arm.
# Protocol after embassy-rs cyw43 (bus.rs, consts.rs) and the CYW43439
# datasheet. Plan and names: newpico2.md, stage C.
# Upload into the RAM dictionary with amforth-shell. Lines under 90 chars.

# decimal

# --- cyw.wl: the chip's pins ----------------------------------------------

# ================================================================================
# : cyw.wl.reset ( -- )   \ power-cycle the chip
# ================================================================================
COLON "cyw.wl.reset", CYWDOTWLDOTRESET /* ( -- ) power-cycle the chip */
    # cyw.wl.pins  cyw.wl.off #20 ms  cyw.wl.on #250 ms ;
    .word XT_CYW_WL_PINS, XT_CYW_WL_OFF, XT_DOLITERAL, 0x14, XT_MS, XT_CYW_WL_ON, XT_DOLITERAL, 0xFA, XT_MS, XT_EXIT
END CYWDOTWLDOTRESET

# --- cyw.spi: gSPI bus ----------------------------------------------------

# ================================================================================
# 0 constant cyw.spi.f-bus   \ functions: bus registers (F0)
# ================================================================================
CONSTANT "cyw.spi.f-bus", CYWDOTSPIDOTFMINUSBUS, 0x0
END CYWDOTSPIDOTFMINUSBUS
# ================================================================================
# 1 constant cyw.spi.f-bp   \ backplane (F1)
# ================================================================================
CONSTANT "cyw.spi.f-bp", CYWDOTSPIDOTFMINUSBP, 0x1
END CYWDOTSPIDOTFMINUSBP
# ================================================================================
# 2 constant cyw.spi.f-wlan   \ WLAN packets (F2)
# ================================================================================
CONSTANT "cyw.spi.f-wlan", CYWDOTSPIDOTFMINUSWLAN, 0x2
END CYWDOTSPIDOTFMINUSWLAN

# ================================================================================
# $00 constant cyw.spi.ctrl   \ F0 registers: bus control
# ================================================================================
CONSTANT "cyw.spi.ctrl", CYWDOTSPIDOTCTRL, 0x0
END CYWDOTSPIDOTCTRL
# ================================================================================
# $14 constant cyw.spi.test-ro   \ reads FEEDBEAD
# ================================================================================
CONSTANT "cyw.spi.test-ro", CYWDOTSPIDOTTESTMINUSRO, 0x14
END CYWDOTSPIDOTTESTMINUSRO
# ================================================================================
# $18 constant cyw.spi.test-rw   \ read / write test register
# ================================================================================
CONSTANT "cyw.spi.test-rw", CYWDOTSPIDOTTESTMINUSRW, 0x18
END CYWDOTSPIDOTTESTMINUSRW

# ================================================================================
# $000304B1 constant cyw.spi.ctrl-32
# ================================================================================
CONSTANT "cyw.spi.ctrl-32", CYWDOTSPIDOTCTRLMINUS32, 0x304B1
/*
   bus control: WORD_LENGTH_32 HIGH_SPEED INTERRUPT_POLARITY_HIGH WAKE_UP,
   response delay 4, STATUS_ENABLE INTR_WITH_STATUS
*/
END CYWDOTSPIDOTCTRLMINUS32
# ================================================================================
# $1d constant cyw.spi.resp-delay-f1   \ F1 read padding, bytes
# ================================================================================
CONSTANT "cyw.spi.resp-delay-f1", CYWDOTSPIDOTRESPMINUSDELAYMINUSF1, 0x1D
END CYWDOTSPIDOTRESPMINUSDELAYMINUSF1
# ================================================================================
# $04 constant cyw.spi.irq   \ 16 bit, write 1 to clear
# ================================================================================
CONSTANT "cyw.spi.irq", CYWDOTSPIDOTIRQ, 0x4
END CYWDOTSPIDOTIRQ
# ================================================================================
# $06 constant cyw.spi.irq-enable   \ 16 bit
# ================================================================================
CONSTANT "cyw.spi.irq-enable", CYWDOTSPIDOTIRQMINUSENABLE, 0x6
END CYWDOTSPIDOTIRQMINUSENABLE
# =====================================================================================
# $99 constant cyw.spi.irq-errors   \ DATA_UNAVAILABLE CMD_ERROR DATA_ERROR F1_OVERFLOW
# =====================================================================================
CONSTANT "cyw.spi.irq-errors", CYWDOTSPIDOTIRQMINUSERRORS, 0x99
END CYWDOTSPIDOTIRQMINUSERRORS
# ========================================================================================
# $20BE constant cyw.spi.irq-wanted   \ FIFO, errors, F2 packet, F1 overflow, F1_INTR (BT)
# ========================================================================================
CONSTANT "cyw.spi.irq-wanted", CYWDOTSPIDOTIRQMINUSWANTED, 0x20BE
END CYWDOTSPIDOTIRQMINUSWANTED

# ================================================================================
# : cyw.spi.swap16 ( x -- x' )   \ swap the 16-bit halves (16-bit-swapped mode)
# ================================================================================
COLON "cyw.spi.swap16", CYWDOTSPIDOTSWAP16 /* ( x -- x' ) swap the 16-bit halves (16-bit-swapped mode) */
    # dup #16 lshift  swap #16 rshift or ;
    .word XT_DUP, XT_DOLITERAL, 0x10, XT_LSHIFT, XT_SWAP, XT_DOLITERAL, 0x10, XT_RSHIFT, XT_OR, XT_EXIT
END CYWDOTSPIDOTSWAP16

# ================================================================================
# variable cyw.spi.status   \ status word of the last 32-bit access
# ================================================================================
VARIABLE "cyw.spi.status", CYWDOTSPIDOTSTATUS
END CYWDOTSPIDOTSTATUS
# ================================================================================
# variable cyw.spi.tries   \ FEEDBEAD polls cyw.spi.init needed
# ================================================================================
VARIABLE "cyw.spi.tries", CYWDOTSPIDOTTRIES
END CYWDOTSPIDOTTRIES
# ================================================================================
# 2 nvariable cyw.spi.buf   \ command word, data word
# ================================================================================
NVARIABLE "cyw.spi.buf", CYWDOTSPIDOTBUF, 2
END CYWDOTSPIDOTBUF

# ================================================================================
# : cyw.spi.cmd ( write? fn addr len -- cmd )   \ gSPI command word, incrementing
# ================================================================================
COLON "cyw.spi.cmd", CYWDOTSPIDOTCMD /* ( write? fn addr len -- cmd ) gSPI command word, incrementing */
    # $7ff and  swap $1ffff and #11 lshift or  swap 3 and #28 lshift or
    .word XT_DOLITERAL, 0x7FF, XT_AND, XT_SWAP, XT_DOLITERAL, 0x1FFFF, XT_AND, XT_DOLITERAL, 0xB, XT_LSHIFT, XT_OR, XT_SWAP, XT_DOLITERAL, 0x3, XT_AND, XT_DOLITERAL, 0x1C, XT_LSHIFT, XT_OR
    # swap if $80000000 or then  $40000000 or ;
    .word XT_SWAP, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0x80000000, XT_OR
1:  .word XT_DOLITERAL, 0x40000000, XT_OR, XT_EXIT
END CYWDOTSPIDOTCMD

# ================================================================================
# : cyw.spi@ ( fn addr len -- x )
# ================================================================================
COLON "cyw.spi@", CYWDOTSPIAT /* ( fn addr len -- x ) */
/*
   32-bit mode (after cyw.spi.init), len 1..4 bytes
*/
    # >r >r >r false r> r> r> cyw.spi.cmd
    .word XT_TO_R, XT_TO_R, XT_TO_R, XT_FALSE, XT_R_FROM, XT_R_FROM, XT_R_FROM, XT_CYWDOTSPIDOTCMD
    # cyw.spi.buf 1 cyw.spi.rx cyw.spi.status !  cyw.spi.buf @ ;
    .word XT_CYWDOTSPIDOTBUF, XT_ONE, XT_CYW_SPI_RX, XT_CYWDOTSPIDOTSTATUS, XT_STORE, XT_CYWDOTSPIDOTBUF, XT_FETCH, XT_EXIT
END CYWDOTSPIAT
# ================================================================================
# : cyw.spi! ( x fn addr len -- )
# ================================================================================
COLON "cyw.spi!", CYWDOTSPIBANG /* ( x fn addr len -- ) */
    # >r >r >r true r> r> r> cyw.spi.cmd cyw.spi.buf !  cyw.spi.buf cell+ !
    .word XT_TO_R, XT_TO_R, XT_TO_R, XT_TRUE, XT_R_FROM, XT_R_FROM, XT_R_FROM, XT_CYWDOTSPIDOTCMD, XT_CYWDOTSPIDOTBUF, XT_STORE, XT_CYWDOTSPIDOTBUF, XT_CELLPLUS, XT_STORE
    # cyw.spi.buf 2 cyw.spi.tx cyw.spi.status ! ;
    .word XT_CYWDOTSPIDOTBUF, XT_TWO, XT_CYW_SPI_TX, XT_CYWDOTSPIDOTSTATUS, XT_STORE, XT_EXIT
END CYWDOTSPIBANG

# ================================================================================
# : cyw.spi.s@ ( addr -- x )
# ================================================================================
COLON "cyw.spi.s@", CYWDOTSPIDOTSAT /* ( addr -- x ) */
/*
   16-bit-swapped mode (the state after power-up), bus registers only
*/
    # false cyw.spi.f-bus rot 4 cyw.spi.cmd cyw.spi.swap16
    .word XT_FALSE, XT_CYWDOTSPIDOTFMINUSBUS, XT_ROT, XT_FOUR, XT_CYWDOTSPIDOTCMD, XT_CYWDOTSPIDOTSWAP16
    # cyw.spi.buf 1 cyw.spi.rx drop  cyw.spi.buf @ cyw.spi.swap16 ;
    .word XT_CYWDOTSPIDOTBUF, XT_ONE, XT_CYW_SPI_RX, XT_DROP, XT_CYWDOTSPIDOTBUF, XT_FETCH, XT_CYWDOTSPIDOTSWAP16, XT_EXIT
END CYWDOTSPIDOTSAT
# ================================================================================
# : cyw.spi.s! ( x addr -- )
# ================================================================================
COLON "cyw.spi.s!", CYWDOTSPIDOTSBANG /* ( x addr -- ) */
    # true cyw.spi.f-bus rot 4 cyw.spi.cmd cyw.spi.swap16 cyw.spi.buf !
    .word XT_TRUE, XT_CYWDOTSPIDOTFMINUSBUS, XT_ROT, XT_FOUR, XT_CYWDOTSPIDOTCMD, XT_CYWDOTSPIDOTSWAP16, XT_CYWDOTSPIDOTBUF, XT_STORE
    # cyw.spi.swap16 cyw.spi.buf cell+ !  cyw.spi.buf 2 cyw.spi.tx drop ;
    .word XT_CYWDOTSPIDOTSWAP16, XT_CYWDOTSPIDOTBUF, XT_CELLPLUS, XT_STORE, XT_CYWDOTSPIDOTBUF, XT_TWO, XT_CYW_SPI_TX, XT_DROP, XT_EXIT
END CYWDOTSPIDOTSBANG

# ================================================================================
# : cyw.spi.feedbead? ( -- f )   \ poll test-ro, up to 50 reads
# ================================================================================
COLON "cyw.spi.feedbead?", CYWDOTSPIDOTFEEDBEADQ /* ( -- f ) poll test-ro, up to 50 reads */
    # #50 0 do
    .word XT_DOLITERAL, 0x32, XT_ZERO, XT_DODO
1:
    # cyw.spi.test-ro cyw.spi.s@ $FEEDBEAD = if i 1+ cyw.spi.tries ! true unloop exit then
    .word XT_CYWDOTSPIDOTTESTMINUSRO, XT_CYWDOTSPIDOTSAT, XT_DOLITERAL, 0xFEEDBEAD, XT_EQUAL, XT_DOCONDBRANCH, 2f, XT_I, XT_1PLUS, XT_CYWDOTSPIDOTTRIES, XT_STORE, XT_TRUE, XT_UNLOOP, XT_FINISH
2:
    # loop  false ;
    .word XT_DOLOOP, 1b, XT_FALSE, XT_EXIT
END CYWDOTSPIDOTFEEDBEADQ

# ================================================================================
# : cyw.spi.init ( -- f )   \ power-cycle, FEEDBEAD, switch to 32-bit mode
# ================================================================================
COLON "cyw.spi.init", CYWDOTSPIDOTINIT /* ( -- f ) power-cycle, FEEDBEAD, switch to 32-bit mode */
    # cyw.wl.reset
    .word XT_CYWDOTWLDOTRESET
    # cyw.spi.feedbead? 0= if ." no FEEDBEAD" cr false exit then
    .word XT_CYWDOTSPIDOTFEEDBEADQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f
    STRING "no FEEDBEAD"
    .word XT_TYPE, XT_CR, XT_FALSE, XT_FINISH
1:
    # $12345678 cyw.spi.test-rw cyw.spi.s!
    .word XT_DOLITERAL, 0x12345678, XT_CYWDOTSPIDOTTESTMINUSRW, XT_CYWDOTSPIDOTSBANG
    # cyw.spi.test-rw cyw.spi.s@ $12345678 <> if ." test-rw (16) failed" cr false exit then
    .word XT_CYWDOTSPIDOTTESTMINUSRW, XT_CYWDOTSPIDOTSAT, XT_DOLITERAL, 0x12345678, XT_NOTEQUAL, XT_DOCONDBRANCH, 2f
    STRING "test-rw (16) failed"
    .word XT_TYPE, XT_CR, XT_FALSE, XT_FINISH
2:
    # cyw.spi.ctrl-32 cyw.spi.ctrl cyw.spi.s!
    .word XT_CYWDOTSPIDOTCTRLMINUS32, XT_CYWDOTSPIDOTCTRL, XT_CYWDOTSPIDOTSBANG
    # cyw.spi.f-bus cyw.spi.test-ro 4 cyw.spi@ $FEEDBEAD <>
    .word XT_CYWDOTSPIDOTFMINUSBUS, XT_CYWDOTSPIDOTTESTMINUSRO, XT_FOUR, XT_CYWDOTSPIAT, XT_DOLITERAL, 0xFEEDBEAD, XT_NOTEQUAL
    # if ." FEEDBEAD (32) failed" cr false exit then
    .word XT_DOCONDBRANCH, 3f
    STRING "FEEDBEAD (32) failed"
    .word XT_TYPE, XT_CR, XT_FALSE, XT_FINISH
3:
    # $9ABCDEF0 cyw.spi.f-bus cyw.spi.test-rw 4 cyw.spi!
    .word XT_DOLITERAL, 0x9ABCDEF0, XT_CYWDOTSPIDOTFMINUSBUS, XT_CYWDOTSPIDOTTESTMINUSRW, XT_FOUR, XT_CYWDOTSPIBANG
    # cyw.spi.f-bus cyw.spi.test-rw 4 cyw.spi@ $9ABCDEF0 <>
    .word XT_CYWDOTSPIDOTFMINUSBUS, XT_CYWDOTSPIDOTTESTMINUSRW, XT_FOUR, XT_CYWDOTSPIAT, XT_DOLITERAL, 0x9ABCDEF0, XT_NOTEQUAL
    # if ." test-rw (32) failed" cr false exit then
    .word XT_DOCONDBRANCH, 4f
    STRING "test-rw (32) failed"
    .word XT_TYPE, XT_CR, XT_FALSE, XT_FINISH
4:
    # 4 cyw.spi.f-bus cyw.spi.resp-delay-f1 1 cyw.spi!
    .word XT_FOUR, XT_CYWDOTSPIDOTFMINUSBUS, XT_CYWDOTSPIDOTRESPMINUSDELAYMINUSF1, XT_ONE, XT_CYWDOTSPIBANG
    # cyw.spi.irq-errors cyw.spi.f-bus cyw.spi.irq 1 cyw.spi!
    .word XT_CYWDOTSPIDOTIRQMINUSERRORS, XT_CYWDOTSPIDOTFMINUSBUS, XT_CYWDOTSPIDOTIRQ, XT_ONE, XT_CYWDOTSPIBANG
    # cyw.spi.irq-wanted cyw.spi.f-bus cyw.spi.irq-enable 2 cyw.spi!
    .word XT_CYWDOTSPIDOTIRQMINUSWANTED, XT_CYWDOTSPIDOTFMINUSBUS, XT_CYWDOTSPIDOTIRQMINUSENABLE, XT_TWO, XT_CYWDOTSPIBANG
    # true ;
    .word XT_TRUE, XT_EXIT
END CYWDOTSPIDOTINIT

# ================================================================================
# : cyw.spi.f1@ ( addr len -- x )
# ================================================================================
COLON "cyw.spi.f1@", CYWDOTSPIDOTF1AT /* ( addr len -- x ) */
/*
   F1 (backplane) reads: the first word read is the response-delay padding
*/
    # >r >r false cyw.spi.f-bp r> r> cyw.spi.cmd
    .word XT_TO_R, XT_TO_R, XT_FALSE, XT_CYWDOTSPIDOTFMINUSBP, XT_R_FROM, XT_R_FROM, XT_CYWDOTSPIDOTCMD
    # cyw.spi.buf 2 cyw.spi.rx cyw.spi.status !  cyw.spi.buf cell+ @ ;
    .word XT_CYWDOTSPIDOTBUF, XT_TWO, XT_CYW_SPI_RX, XT_CYWDOTSPIDOTSTATUS, XT_STORE, XT_CYWDOTSPIDOTBUF, XT_CELLPLUS, XT_FETCH, XT_EXIT
END CYWDOTSPIDOTF1AT

# --- cyw.bp: backplane --------------------------------------------------

# ================================================================================
# $10008 constant cyw.bp.f2-watermark   \ F1 registers, 8 bit
# ================================================================================
CONSTANT "cyw.bp.f2-watermark", CYWDOTBPDOTF2MINUSWATERMARK, 0x10008
END CYWDOTBPDOTF2MINUSWATERMARK
# ================================================================================
# $1000A constant cyw.bp.win-low   \ backplane window, address bits 15..8
# ================================================================================
CONSTANT "cyw.bp.win-low", CYWDOTBPDOTWINMINUSLOW, 0x1000A
END CYWDOTBPDOTWINMINUSLOW
# ================================================================================
# $1000B constant cyw.bp.win-mid   \ bits 23..16
# ================================================================================
CONSTANT "cyw.bp.win-mid", CYWDOTBPDOTWINMINUSMID, 0x1000B
END CYWDOTBPDOTWINMINUSMID
# ================================================================================
# $1000C constant cyw.bp.win-high   \ bits 31..24
# ================================================================================
CONSTANT "cyw.bp.win-high", CYWDOTBPDOTWINMINUSHIGH, 0x1000C
END CYWDOTBPDOTWINMINUSHIGH
# ================================================================================
# $1000E constant cyw.bp.clock-csr
# ================================================================================
CONSTANT "cyw.bp.clock-csr", CYWDOTBPDOTCLOCKMINUSCSR, 0x1000E
END CYWDOTBPDOTCLOCKMINUSCSR
# ================================================================================
# $08 constant cyw.bp.alp-req   \ in cyw.bp.clock-csr
# ================================================================================
CONSTANT "cyw.bp.alp-req", CYWDOTBPDOTALPMINUSREQ, 0x8
END CYWDOTBPDOTALPMINUSREQ
# ================================================================================
# $40 constant cyw.bp.alp-avail
# ================================================================================
CONSTANT "cyw.bp.alp-avail", CYWDOTBPDOTALPMINUSAVAIL, 0x40
END CYWDOTBPDOTALPMINUSAVAIL

# ================================================================================
# : cyw.bp.reg@ ( reg -- c )  1 cyw.spi.f1@ $ff and ;
# ================================================================================
COLON "cyw.bp.reg@", CYWDOTBPDOTREGAT /* ( reg -- c ) */
.word XT_ONE, XT_CYWDOTSPIDOTF1AT, XT_DOLITERAL, 0xFF, XT_AND, XT_EXIT
END CYWDOTBPDOTREGAT
# ================================================================================
# : cyw.bp.reg! ( c reg -- )  cyw.spi.f-bp swap 1 cyw.spi! ;
# ================================================================================
COLON "cyw.bp.reg!", CYWDOTBPDOTREGBANG /* ( c reg -- ) */
.word XT_CYWDOTSPIDOTFMINUSBP, XT_SWAP, XT_ONE, XT_CYWDOTSPIBANG, XT_EXIT
END CYWDOTBPDOTREGBANG

# ================================================================================
# variable cyw.bp.win   \ window now set (address bits 31..15)
# ================================================================================
VARIABLE "cyw.bp.win", CYWDOTBPDOTWIN
END CYWDOTBPDOTWIN
# ================================================================================
# : cyw.bp.win-reset ( -- )  $AAAAAAAA cyw.bp.win ! ;   \ never matches
# ================================================================================
COLON "cyw.bp.win-reset", CYWDOTBPDOTWINMINUSRESET /* ( -- ) */
.word XT_DOLITERAL, 0xAAAAAAAA, XT_CYWDOTBPDOTWIN, XT_STORE, XT_EXIT
END CYWDOTBPDOTWINMINUSRESET
# ================================================================================
# : cyw.bp.window ( addr -- )   \ point the 32 KB window at addr
# ================================================================================
COLON "cyw.bp.window", CYWDOTBPDOTWINDOW /* ( addr -- ) point the 32 KB window at addr */
    # $FFFF8000 and  dup cyw.bp.win @ = if drop exit then
    .word XT_DOLITERAL, 0xFFFF8000, XT_AND, XT_DUP, XT_CYWDOTBPDOTWIN, XT_FETCH, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_FINISH
1:
    # dup  8 rshift $ff and cyw.bp.win-low  cyw.bp.reg!
    .word XT_DUP, XT_DOLITERAL, 0x8, XT_RSHIFT, XT_DOLITERAL, 0xFF, XT_AND, XT_CYWDOTBPDOTWINMINUSLOW, XT_CYWDOTBPDOTREGBANG
    # dup #16 rshift $ff and cyw.bp.win-mid  cyw.bp.reg!
    .word XT_DUP, XT_DOLITERAL, 0x10, XT_RSHIFT, XT_DOLITERAL, 0xFF, XT_AND, XT_CYWDOTBPDOTWINMINUSMID, XT_CYWDOTBPDOTREGBANG
    # dup #24 rshift         cyw.bp.win-high cyw.bp.reg!
    .word XT_DUP, XT_DOLITERAL, 0x18, XT_RSHIFT, XT_CYWDOTBPDOTWINMINUSHIGH, XT_CYWDOTBPDOTREGBANG
    # cyw.bp.win ! ;
    .word XT_CYWDOTBPDOTWIN, XT_STORE, XT_EXIT
END CYWDOTBPDOTWINDOW
# ================================================================================
# : cyw.bp.addr ( addr len -- f1addr len )   \ offset in window, 32-bit flag
# ================================================================================
COLON "cyw.bp.addr", CYWDOTBPDOTADDR /* ( addr len -- f1addr len ) offset in window, 32-bit flag */
    # >r dup cyw.bp.window  $7fff and  r@ 4 = if $8000 or then  r> ;
    .word XT_TO_R, XT_DUP, XT_CYWDOTBPDOTWINDOW, XT_DOLITERAL, 0x7FFF, XT_AND, XT_R_FETCH, XT_FOUR, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0x8000, XT_OR
1:  .word XT_R_FROM, XT_EXIT
END CYWDOTBPDOTADDR

# ================================================================================
# : cyw.bp@ ( addr len -- x )  cyw.bp.addr cyw.spi.f1@ ;   \ len 1..4
# ================================================================================
COLON "cyw.bp@", CYWDOTBPAT /* ( addr len -- x ) */
.word XT_CYWDOTBPDOTADDR, XT_CYWDOTSPIDOTF1AT, XT_EXIT
END CYWDOTBPAT
# ================================================================================
# : cyw.bp! ( x addr len -- )  cyw.bp.addr >r >r cyw.spi.f-bp r> r> cyw.spi! ;
# ================================================================================
COLON "cyw.bp!", CYWDOTBPBANG /* ( x addr len -- ) */
.word XT_CYWDOTBPDOTADDR, XT_TO_R, XT_TO_R, XT_CYWDOTSPIDOTFMINUSBP, XT_R_FROM, XT_R_FROM, XT_CYWDOTSPIBANG, XT_EXIT
END CYWDOTBPBANG
# ================================================================================
# : cyw.bpc@ ( addr -- c )  1 cyw.bp@ $ff and ;
# ================================================================================
COLON "cyw.bpc@", CYWDOTBPCAT /* ( addr -- c ) */
.word XT_ONE, XT_CYWDOTBPAT, XT_DOLITERAL, 0xFF, XT_AND, XT_EXIT
END CYWDOTBPCAT
# ================================================================================
# : cyw.bpc! ( c addr -- )  1 cyw.bp! ;
# ================================================================================
COLON "cyw.bpc!", CYWDOTBPCBANG /* ( c addr -- ) */
.word XT_ONE, XT_CYWDOTBPBANG, XT_EXIT
END CYWDOTBPCBANG

# ================================================================================
# #17 nvariable cyw.bp.buf   \ command word + 16 data words
# ================================================================================
NVARIABLE "cyw.bp.buf", CYWDOTBPDOTBUF, 17
/*
   block write: 64-byte chunks that never cross the 32 KB window
*/
END CYWDOTBPDOTBUF
# ================================================================================
# : cyw.bp.chunk ( src addr n -- )   \ n 1..64, addr 4-aligned
# ================================================================================
COLON "cyw.bp.chunk", CYWDOTBPDOTCHUNK /* ( src addr n -- ) n 1..64, addr 4-aligned */
    # >r  dup cyw.bp.window  $7fff and $8000 or
    .word XT_TO_R, XT_DUP, XT_CYWDOTBPDOTWINDOW, XT_DOLITERAL, 0x7FFF, XT_AND, XT_DOLITERAL, 0x8000, XT_OR
    # true cyw.spi.f-bp rot r@ cyw.spi.cmd cyw.bp.buf !
    .word XT_TRUE, XT_CYWDOTSPIDOTFMINUSBP, XT_ROT, XT_R_FETCH, XT_CYWDOTSPIDOTCMD, XT_CYWDOTBPDOTBUF, XT_STORE
    # cyw.bp.buf cell+ r@ 3 + -4 and move   \ whole words: may read 3 bytes past src+n
    .word XT_CYWDOTBPDOTBUF, XT_CELLPLUS, XT_R_FETCH, XT_DOLITERAL, 0x3, XT_PLUS, XT_DOLITERAL, 0xFFFFFFFC, XT_AND, XT_MOVE
    # cyw.bp.buf r> 3 + 2 rshift 1+ cyw.spi.tx cyw.spi.status ! ;
    .word XT_CYWDOTBPDOTBUF, XT_R_FROM, XT_DOLITERAL, 0x3, XT_PLUS, XT_TWO, XT_RSHIFT, XT_1PLUS, XT_CYW_SPI_TX, XT_CYWDOTSPIDOTSTATUS, XT_STORE, XT_EXIT
END CYWDOTBPDOTCHUNK
# ================================================================================
# : cyw.bp.write ( src addr len -- )   \ copy len bytes to chip memory at addr
# ================================================================================
COLON "cyw.bp.write", CYWDOTBPDOTWRITE /* ( src addr len -- ) copy len bytes to chip memory at addr */
    # begin dup while
1:  .word XT_DUP, XT_DOCONDBRANCH, 2f
    # over $7fff and $8000 swap - over min #64 min  >r
    .word XT_OVER, XT_DOLITERAL, 0x7FFF, XT_AND, XT_DOLITERAL, 0x8000, XT_SWAP, XT_MINUS, XT_OVER, XT_MIN, XT_DOLITERAL, 0x40, XT_MIN, XT_TO_R
    # 2 pick 2 pick r@ cyw.bp.chunk
    .word XT_TWO, XT_PICK, XT_TWO, XT_PICK, XT_R_FETCH, XT_CYWDOTBPDOTCHUNK
    # rot r@ + rot r@ + rot r> -
    .word XT_ROT, XT_R_FETCH, XT_PLUS, XT_ROT, XT_R_FETCH, XT_PLUS, XT_ROT, XT_R_FROM, XT_MINUS
    # repeat  drop 2drop ;
    .word XT_DOBRANCH, 1b
2:  .word XT_DROP, XT_2DROP, XT_EXIT
END CYWDOTBPDOTWRITE

# ================================================================================
# variable cyw.bp.src
# ================================================================================
VARIABLE "cyw.bp.src", CYWDOTBPDOTSRC
/*
   read back the word at every 4 KB and the last whole word, compare
*/
END CYWDOTBPDOTSRC
# ================================================================================
# variable cyw.bp.dst
# ================================================================================
VARIABLE "cyw.bp.dst", CYWDOTBPDOTDST
END CYWDOTBPDOTDST
# ====================================================================================
# : cyw.bp.same? ( off -- f )  dup cyw.bp.dst @ + 4 cyw.bp@  swap cyw.bp.src @ + @ = ;
# ====================================================================================
COLON "cyw.bp.same?", CYWDOTBPDOTSAMEQ /* ( off -- f ) */
.word XT_DUP, XT_CYWDOTBPDOTDST, XT_FETCH, XT_PLUS, XT_FOUR, XT_CYWDOTBPAT, XT_SWAP, XT_CYWDOTBPDOTSRC, XT_FETCH, XT_PLUS, XT_FETCH, XT_EQUAL, XT_EXIT
END CYWDOTBPDOTSAMEQ
# ================================================================================
# : cyw.bp.check ( src addr len -- f )   \ len >= 4, src and addr 4-aligned
# ================================================================================
COLON "cyw.bp.check", CYWDOTBPDOTCHECK /* ( src addr len -- f ) len >= 4, src and addr 4-aligned */
    # -4 and 4 -  >r  cyw.bp.dst !  cyw.bp.src !
    .word XT_DOLITERAL, 0xFFFFFFFC, XT_AND, XT_FOUR, XT_MINUS, XT_TO_R, XT_CYWDOTBPDOTDST, XT_STORE, XT_CYWDOTBPDOTSRC, XT_STORE
    # r@ cyw.bp.same?  r> 0 ?do  i cyw.bp.same? and  #4096 +loop ;
    .word XT_R_FETCH, XT_CYWDOTBPDOTSAMEQ, XT_R_FROM, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_I, XT_CYWDOTBPDOTSAMEQ, XT_AND, XT_DOLITERAL, 0x1000, XT_DOPLUSLOOP, 2b
1:  .word XT_EXIT
END CYWDOTBPDOTCHECK

# --- cyw: the chip ------------------------------------------------------

# ================================================================================
# $18000000 constant cyw.chipcommon   \ chip ID in bits 15..0, rev in 19..16
# ================================================================================
CONSTANT "cyw.chipcommon", CYWDOTCHIPCOMMON, 0x18000000
END CYWDOTCHIPCOMMON

# ================================================================================
# : cyw.alp ( -- f )   \ request the ALP clock, wait up to 100 ms
# ================================================================================
COLON "cyw.alp", CYWDOTALP /* ( -- f ) request the ALP clock, wait up to 100 ms */
    # cyw.bp.alp-req cyw.bp.clock-csr cyw.bp.reg!
    .word XT_CYWDOTBPDOTALPMINUSREQ, XT_CYWDOTBPDOTCLOCKMINUSCSR, XT_CYWDOTBPDOTREGBANG
    # $10 cyw.bp.f2-watermark cyw.bp.reg!
    .word XT_DOLITERAL, 0x10, XT_CYWDOTBPDOTF2MINUSWATERMARK, XT_CYWDOTBPDOTREGBANG
    # cyw.bp.f2-watermark cyw.bp.reg@ $10 <> if ." watermark failed" cr false exit then
    .word XT_CYWDOTBPDOTF2MINUSWATERMARK, XT_CYWDOTBPDOTREGAT, XT_DOLITERAL, 0x10, XT_NOTEQUAL, XT_DOCONDBRANCH, 1f
    STRING "watermark failed"
    .word XT_TYPE, XT_CR, XT_FALSE, XT_FINISH
1:
    # #100 0 do
    .word XT_DOLITERAL, 0x64, XT_ZERO, XT_DODO
2:
    # cyw.bp.clock-csr cyw.bp.reg@ cyw.bp.alp-avail and
    .word XT_CYWDOTBPDOTCLOCKMINUSCSR, XT_CYWDOTBPDOTREGAT, XT_CYWDOTBPDOTALPMINUSAVAIL, XT_AND
    # if 0 cyw.bp.clock-csr cyw.bp.reg! true unloop exit then  1 ms
    .word XT_DOCONDBRANCH, 3f, XT_ZERO, XT_CYWDOTBPDOTCLOCKMINUSCSR, XT_CYWDOTBPDOTREGBANG, XT_TRUE, XT_UNLOOP, XT_FINISH
3:  .word XT_ONE, XT_MS
    # loop  ." no ALP clock" cr false ;
    .word XT_DOLOOP, 2b
    STRING "no ALP clock"
    .word XT_TYPE, XT_CR, XT_FALSE, XT_EXIT
END CYWDOTALP
# ================================================================================
# : cyw.id ( -- id )  cyw.chipcommon 2 cyw.bp@ $ffff and ;   \ 43439 = $A9AF
# ================================================================================
COLON "cyw.id", CYWDOTID /* ( -- id ) */
.word XT_CYWDOTCHIPCOMMON, XT_TWO, XT_CYWDOTBPAT, XT_DOLITERAL, 0xFFFF, XT_AND, XT_EXIT
END CYWDOTID

# ================================================================================
# $18103000 constant cyw.core-wlan   \ ARM CM3 (WLAN) core wrapper
# ================================================================================
CONSTANT "cyw.core-wlan", CYWDOTCOREMINUSWLAN, 0x18103000
/*
   cores (embassy chip.rs / whd_chip.c): wrapper base addresses, CYW43439
*/
END CYWDOTCOREMINUSWLAN
# ================================================================================
# $18104000 constant cyw.core-socsram   \ SOCSRAM core wrapper
# ================================================================================
CONSTANT "cyw.core-socsram", CYWDOTCOREMINUSSOCSRAM, 0x18104000
END CYWDOTCOREMINUSSOCSRAM
# ================================================================================
# $18004000 constant cyw.socsram   \ SOCSRAM core registers
# ================================================================================
CONSTANT "cyw.socsram", CYWDOTSOCSRAM, 0x18004000
END CYWDOTSOCSRAM
# ================================================================================
# $18002000 constant cyw.sdiod   \ SDIO / SPI device core registers
# ================================================================================
CONSTANT "cyw.sdiod", CYWDOTSDIOD, 0x18002000
END CYWDOTSDIOD
# ================================================================================
# $408 constant cyw.ioctrl   \ wrapper offsets
# ================================================================================
CONSTANT "cyw.ioctrl", CYWDOTIOCTRL, 0x408
END CYWDOTIOCTRL
# ================================================================================
# $800 constant cyw.resetctrl
# ================================================================================
CONSTANT "cyw.resetctrl", CYWDOTRESETCTRL, 0x800
END CYWDOTRESETCTRL
# ================================================================================
# $01 constant cyw.io-clock-en
# ================================================================================
CONSTANT "cyw.io-clock-en", CYWDOTIOMINUSCLOCKMINUSEN, 0x1
END CYWDOTIOMINUSCLOCKMINUSEN
# ================================================================================
# $02 constant cyw.io-fgc
# ================================================================================
CONSTANT "cyw.io-fgc", CYWDOTIOMINUSFGC, 0x2
END CYWDOTIOMINUSFGC
# ================================================================================
# $24 constant cyw.sdio-int-host-mask   \ in cyw.sdiod
# ================================================================================
CONSTANT "cyw.sdio-int-host-mask", CYWDOTSDIOMINUSINTMINUSHOSTMINUSMASK, 0x24
END CYWDOTSDIOMINUSINTMINUSHOSTMINUSMASK
# ================================================================================
# #512 #1024 * constant cyw.ram-size   \ chip RAM at address 0
# ================================================================================
CONSTANT "cyw.ram-size", CYWDOTRAMMINUSSIZE, 0x80000
END CYWDOTRAMMINUSSIZE
# ================================================================================
# $80 constant cyw.bp.ht-avail   \ in cyw.bp.clock-csr
# ================================================================================
CONSTANT "cyw.bp.ht-avail", CYWDOTBPDOTHTMINUSAVAIL, 0x80
END CYWDOTBPDOTHTMINUSAVAIL
# ================================================================================
# $10 constant cyw.bp.ht-req   \ in cyw.bp.clock-csr
# ================================================================================
CONSTANT "cyw.bp.ht-req", CYWDOTBPDOTHTMINUSREQ, 0x10
END CYWDOTBPDOTHTMINUSREQ
# ================================================================================
# $1000F constant cyw.bp.pull-up   \ F1 register: SDIO pad pull-ups
# ================================================================================
CONSTANT "cyw.bp.pull-up", CYWDOTBPDOTPULLMINUSUP, 0x1000F
END CYWDOTBPDOTPULLMINUSUP
# ================================================================================
# $08 constant cyw.spi.bus-status   \ F0, 32 bit
# ================================================================================
CONSTANT "cyw.spi.bus-status", CYWDOTSPIDOTBUSMINUSSTATUS, 0x8
END CYWDOTSPIDOTBUSMINUSSTATUS
# ================================================================================
# $20 constant cyw.spi.f2-rx-ready   \ in cyw.spi.bus-status
# ================================================================================
CONSTANT "cyw.spi.f2-rx-ready", CYWDOTSPIDOTF2MINUSRXMINUSREADY, 0x20
END CYWDOTSPIDOTF2MINUSRXMINUSREADY

# ================================================================================
# : cyw.core-disable ( core -- )   \ put a core into reset
# ================================================================================
COLON "cyw.core-disable", CYWDOTCOREMINUSDISABLE /* ( core -- ) put a core into reset */
    # dup cyw.resetctrl + cyw.bpc@ drop
    .word XT_DUP, XT_CYWDOTRESETCTRL, XT_PLUS, XT_CYWDOTBPCAT, XT_DROP
    # dup cyw.resetctrl + cyw.bpc@ 1 and if drop exit then   \ already in reset
    .word XT_DUP, XT_CYWDOTRESETCTRL, XT_PLUS, XT_CYWDOTBPCAT, XT_ONE, XT_AND, XT_DOCONDBRANCH, 1f, XT_DROP, XT_FINISH
1:
    # 0 over cyw.ioctrl + cyw.bpc!  dup cyw.ioctrl + cyw.bpc@ drop  1 ms
    .word XT_ZERO, XT_OVER, XT_CYWDOTIOCTRL, XT_PLUS, XT_CYWDOTBPCBANG, XT_DUP, XT_CYWDOTIOCTRL, XT_PLUS, XT_CYWDOTBPCAT, XT_DROP, XT_ONE, XT_MS
    # 1 over cyw.resetctrl + cyw.bpc!  cyw.resetctrl + cyw.bpc@ drop ;
    .word XT_ONE, XT_OVER, XT_CYWDOTRESETCTRL, XT_PLUS, XT_CYWDOTBPCBANG, XT_CYWDOTRESETCTRL, XT_PLUS, XT_CYWDOTBPCAT, XT_DROP, XT_EXIT
END CYWDOTCOREMINUSDISABLE
# ================================================================================
# : cyw.core-reset ( core -- )   \ reset a core and let it run
# ================================================================================
COLON "cyw.core-reset", CYWDOTCOREMINUSRESET /* ( core -- ) reset a core and let it run */
    # dup cyw.core-disable
    .word XT_DUP, XT_CYWDOTCOREMINUSDISABLE
    # cyw.io-fgc cyw.io-clock-en or over cyw.ioctrl + cyw.bpc!
    .word XT_CYWDOTIOMINUSFGC, XT_CYWDOTIOMINUSCLOCKMINUSEN, XT_OR, XT_OVER, XT_CYWDOTIOCTRL, XT_PLUS, XT_CYWDOTBPCBANG
    # dup cyw.ioctrl + cyw.bpc@ drop
    .word XT_DUP, XT_CYWDOTIOCTRL, XT_PLUS, XT_CYWDOTBPCAT, XT_DROP
    # 0 over cyw.resetctrl + cyw.bpc!  1 ms
    .word XT_ZERO, XT_OVER, XT_CYWDOTRESETCTRL, XT_PLUS, XT_CYWDOTBPCBANG, XT_ONE, XT_MS
    # cyw.io-clock-en over cyw.ioctrl + cyw.bpc!  cyw.ioctrl + cyw.bpc@ drop  1 ms ;
    .word XT_CYWDOTIOMINUSCLOCKMINUSEN, XT_OVER, XT_CYWDOTIOCTRL, XT_PLUS, XT_CYWDOTBPCBANG, XT_CYWDOTIOCTRL, XT_PLUS, XT_CYWDOTBPCAT, XT_DROP, XT_ONE, XT_MS, XT_EXIT
END CYWDOTCOREMINUSRESET
# ================================================================================
# : cyw.core-up? ( core -- f )
# ================================================================================
COLON "cyw.core-up?", CYWDOTCOREMINUSUPQ /* ( core -- f ) */
    # dup cyw.ioctrl + cyw.bpc@  cyw.io-fgc cyw.io-clock-en or and  cyw.io-clock-en =
    .word XT_DUP, XT_CYWDOTIOCTRL, XT_PLUS, XT_CYWDOTBPCAT, XT_CYWDOTIOMINUSFGC, XT_CYWDOTIOMINUSCLOCKMINUSEN, XT_OR, XT_AND, XT_CYWDOTIOMINUSCLOCKMINUSEN, XT_EQUAL
    # swap cyw.resetctrl + cyw.bpc@ 1 and 0=  and ;
    .word XT_SWAP, XT_CYWDOTRESETCTRL, XT_PLUS, XT_CYWDOTBPCAT, XT_ONE, XT_AND, XT_ZEROEQUAL, XT_AND, XT_EXIT
END CYWDOTCOREMINUSUPQ

# =================================================================================
# : cyw.blob ( c-addr u -- addr len )   \ file data in place; throws -38 if missing
# =================================================================================
COLON "cyw.blob", CYWDOTBLOB /* ( c-addr u -- addr len ) file data in place; throws -38 if missing */
/*
   blobs come from the file system (stage F), names as in toolchain/cyw43-firmware
*/
    # 2dup fs.file? if  2swap 2drop exit  then
    .word XT_2DUP, XT_FSDOTFILEQ, XT_DOCONDBRANCH, 1f, XT_2SWAP, XT_2DROP, XT_FINISH
1:
    # ." cyw.blob: no file " type cr  #-38 throw ;
    STRING "cyw.blob: no file "
    .word XT_TYPE, XT_TYPE, XT_CR, XT_DOLITERAL, 0xFFFFFFDA, XT_THROW, XT_EXIT
END CYWDOTBLOB

# ================================================================================
# : cyw.fw ( -- f )   \ Wi-Fi firmware to chip RAM 0, timed, spot-checked
# ================================================================================
COLON "cyw.fw", CYWDOTFW /* ( -- f ) Wi-Fi firmware to chip RAM 0, timed, spot-checked */
    # cyw.core-wlan cyw.core-disable  cyw.core-socsram cyw.core-disable
    .word XT_CYWDOTCOREMINUSWLAN, XT_CYWDOTCOREMINUSDISABLE, XT_CYWDOTCOREMINUSSOCSRAM, XT_CYWDOTCOREMINUSDISABLE
    # cyw.core-socsram cyw.core-reset
    .word XT_CYWDOTCOREMINUSSOCSRAM, XT_CYWDOTCOREMINUSRESET
    # 3 cyw.socsram $10 + 4 cyw.bp!  0 cyw.socsram $44 + 4 cyw.bp!   \ 4343x: SRAM_3 remap off
    .word XT_DOLITERAL, 0x3, XT_CYWDOTSOCSRAM, XT_DOLITERAL, 0x10, XT_PLUS, XT_FOUR, XT_CYWDOTBPBANG, XT_ZERO, XT_CYWDOTSOCSRAM, XT_DOLITERAL, 0x44, XT_PLUS, XT_FOUR, XT_CYWDOTBPBANG
    # s" 43439A0.bin" cyw.blob  ( addr len )
    STRING "43439A0.bin"
    .word XT_CYWDOTBLOB
    # tick@ >r  2dup 0 swap cyw.bp.write  tick@ r> -
    .word XT_TICKFETCH, XT_TO_R, XT_2DUP, XT_ZERO, XT_SWAP, XT_CYWDOTBPDOTWRITE, XT_TICKFETCH, XT_R_FROM, XT_MINUS
    # ." fw " over . ." bytes, " #1000 / . ." ms" cr
    STRING "fw "
    .word XT_TYPE, XT_OVER, XT_DOT
    STRING "bytes, "
    .word XT_TYPE, XT_DOLITERAL, 0x3E8, XT_SLASH, XT_DOT
    STRING "ms"
    .word XT_TYPE, XT_CR
    # 0 swap cyw.bp.check ;
    .word XT_ZERO, XT_SWAP, XT_CYWDOTBPDOTCHECK, XT_EXIT
END CYWDOTFW

# ================================================================================
# : cyw.nvram-addr ( len -- addr )  3 + -4 and  cyw.ram-size 4 - swap - ;
# ================================================================================
COLON "cyw.nvram-addr", CYWDOTNVRAMMINUSADDR /* ( len -- addr ) */
.word XT_DOLITERAL, 0x3, XT_PLUS, XT_DOLITERAL, 0xFFFFFFFC, XT_AND, XT_CYWDOTRAMMINUSSIZE, XT_FOUR, XT_MINUS, XT_SWAP, XT_MINUS, XT_EXIT
END CYWDOTNVRAMMINUSADDR
# =================================================================================
# : cyw.nvram ( -- f )   \ NVRAM text below the top of chip RAM, length word on top
# =================================================================================
COLON "cyw.nvram", CYWDOTNVRAM /* ( -- f ) NVRAM text below the top of chip RAM, length word on top */
    # s" nvram_rp2040.bin" cyw.blob  ( addr len )
    STRING "nvram_rp2040.bin"
    .word XT_CYWDOTBLOB
    # 2dup dup cyw.nvram-addr swap cyw.bp.write
    .word XT_2DUP, XT_DUP, XT_CYWDOTNVRAMMINUSADDR, XT_SWAP, XT_CYWDOTBPDOTWRITE
    # dup 3 + 2 rshift  dup invert #16 lshift or         ( addr len magic )
    .word XT_DUP, XT_DOLITERAL, 0x3, XT_PLUS, XT_TWO, XT_RSHIFT, XT_DUP, XT_INVERT, XT_DOLITERAL, 0x10, XT_LSHIFT, XT_OR
    # dup cyw.ram-size 4 - 4 cyw.bp!  cyw.ram-size 4 - 4 cyw.bp@ =  >r
    .word XT_DUP, XT_CYWDOTRAMMINUSSIZE, XT_FOUR, XT_MINUS, XT_FOUR, XT_CYWDOTBPBANG, XT_CYWDOTRAMMINUSSIZE, XT_FOUR, XT_MINUS, XT_FOUR, XT_CYWDOTBPAT, XT_EQUAL, XT_TO_R
    # dup cyw.nvram-addr swap cyw.bp.check  r> and ;
    .word XT_DUP, XT_CYWDOTNVRAMMINUSADDR, XT_SWAP, XT_CYWDOTBPDOTCHECK, XT_R_FROM, XT_AND, XT_EXIT
END CYWDOTNVRAM

# ================================================================================
# : cyw.ht ( -- f )   \ wait for the HT clock, up to 500 ms
# ================================================================================
COLON "cyw.ht", CYWDOTHT /* ( -- f ) wait for the HT clock, up to 500 ms */
    # #500 0 do  cyw.bp.clock-csr cyw.bp.reg@ cyw.bp.ht-avail and
    .word XT_DOLITERAL, 0x1F4, XT_ZERO, XT_DODO
1:  .word XT_CYWDOTBPDOTCLOCKMINUSCSR, XT_CYWDOTBPDOTREGAT, XT_CYWDOTBPDOTHTMINUSAVAIL, XT_AND
    # if unloop true exit then  1 ms  loop  false ;
    .word XT_DOCONDBRANCH, 2f, XT_UNLOOP, XT_TRUE, XT_FINISH
2:  .word XT_ONE, XT_MS, XT_DOLOOP, 1b, XT_FALSE, XT_EXIT
END CYWDOTHT
# ====================================================================================
# : cyw.f2-ready ( -- f )   \ wait for the firmware: F2 ready in bus status, up to 1 s
# ====================================================================================
COLON "cyw.f2-ready", CYWDOTF2MINUSREADY /* ( -- f ) wait for the firmware: F2 ready in bus status, up to 1 s */
    # #1000 0 do  cyw.spi.f-bus cyw.spi.bus-status 4 cyw.spi@ cyw.spi.f2-rx-ready and
    .word XT_DOLITERAL, 0x3E8, XT_ZERO, XT_DODO
1:  .word XT_CYWDOTSPIDOTFMINUSBUS, XT_CYWDOTSPIDOTBUSMINUSSTATUS, XT_FOUR, XT_CYWDOTSPIAT, XT_CYWDOTSPIDOTF2MINUSRXMINUSREADY, XT_AND
    # if unloop true exit then  1 ms  loop  false ;
    .word XT_DOCONDBRANCH, 2f, XT_UNLOOP, XT_TRUE, XT_FINISH
2:  .word XT_ONE, XT_MS, XT_DOLOOP, 1b, XT_FALSE, XT_EXIT
END CYWDOTF2MINUSREADY

# ==================================================================================
# variable cyw.wifi.seq   \ sequence number of the next frame to the chip (cyw.wifi)
# ==================================================================================
VARIABLE "cyw.wifi.seq", CYWDOTWIFIDOTSEQ
END CYWDOTWIFIDOTSEQ
# ================================================================================
# variable cyw.wifi.credit   \ highest sequence number the chip takes now
# ================================================================================
VARIABLE "cyw.wifi.credit", CYWDOTWIFIDOTCREDIT
END CYWDOTWIFIDOTCREDIT
# ================================================================================
# variable cyw.running   \ true once cyw.up has finished
# ================================================================================
VARIABLE "cyw.running", CYWDOTRUNNING
END CYWDOTRUNNING
# ================================================================================
# variable cyw.wl.radio   \ true once cyw.wl.up has run (radio brought up)
# ================================================================================
VARIABLE "cyw.wl.radio", CYWDOTWLDOTRADIO
END CYWDOTWLDOTRADIO

# ================================================================================
# variable cyw.lock  true cyw.lock !   \ true = free; compiled into flash it is
# ================================================================================
VARIABLE "cyw.lock", CYWDOTLOCK
/*
   One task at a time talks to the chip: the top-level words (cyw.up, cyw.bt.up,
   cyw.wifi.ioctl, cyw.hci.send, cyw.hci.recv) hold cyw.lock; their waits
   (ms) pause, and another task wanting the chip waits in reserve. Not
   re-entrant: a locked word must not call another one.
*/
END CYWDOTLOCK
# ===================================================================================
# : cyw.locked ( i*x xt -- j*x )   \ execute xt holding cyw.lock; released on a throw
# ===================================================================================
COLON "cyw.locked", CYWDOTLOCKED /* ( i*x xt -- j*x ) execute xt holding cyw.lock; released on a throw */
/*
   0 (held) after a reset: demo releases it
*/
    # cyw.lock reserve  catch  cyw.lock release  throw ;
    .word XT_CYWDOTLOCK, XT_RESERVE, XT_CATCH, XT_CYWDOTLOCK, XT_RELEASE, XT_THROW, XT_EXIT
END CYWDOTLOCKED
# ================================================================================
# : cyw.-task ( n -- )   \ stop task n safely (a task that uses the chip)
# ================================================================================
COLON "cyw.-task", CYWDOTMINUSTASK /* ( n -- ) stop task n safely (a task that uses the chip) */
/*
   Stopping a task that uses the chip: with the lock held here, the task is
   in ms or waiting in reserve, never half way through a chip word. A plain
   -task could freeze it holding the lock, and the next chip word would wait
   for ever. Through cyw.locked, so a throw from -task (a bad task number)
   releases the lock too.
*/
    # ['] -task cyw.locked ;
    .word XT_DOXLITERAL, XT_MINUSTASK, XT_CYWDOTLOCKED, XT_EXIT
END CYWDOTMINUSTASK

# ================================================================================
# : (cyw.up) ( -- )
# ================================================================================
COLON "(cyw.up)", LPARENCYWDOTUPRPAREN /* ( -- ) */
    # 0 cyw.wifi.seq !  0 cyw.wifi.credit !  false cyw.running !  false cyw.wl.radio !
    .word XT_ZERO, XT_CYWDOTWIFIDOTSEQ, XT_STORE, XT_ZERO, XT_CYWDOTWIFIDOTCREDIT, XT_STORE, XT_FALSE, XT_CYWDOTRUNNING, XT_STORE, XT_FALSE, XT_CYWDOTWLDOTRADIO, XT_STORE
    # cyw.spi.init 0= abort" cyw.up: gSPI"
    .word XT_CYWDOTSPIDOTINIT, XT_ZEROEQUAL
    STRING "cyw.up: gSPI"
    .word XT_QABORT
    # cyw.bp.win-reset  cyw.alp 0= abort" cyw.up: ALP clock"
    .word XT_CYWDOTBPDOTWINMINUSRESET, XT_CYWDOTALP, XT_ZEROEQUAL
    STRING "cyw.up: ALP clock"
    .word XT_QABORT
    # cyw.fw 0= abort" cyw.up: firmware readback"
    .word XT_CYWDOTFW, XT_ZEROEQUAL
    STRING "cyw.up: firmware readback"
    .word XT_QABORT
    # cyw.nvram 0= abort" cyw.up: NVRAM readback"
    .word XT_CYWDOTNVRAM, XT_ZEROEQUAL
    STRING "cyw.up: NVRAM readback"
    .word XT_QABORT
    # cyw.core-wlan cyw.core-reset
    .word XT_CYWDOTCOREMINUSWLAN, XT_CYWDOTCOREMINUSRESET
    # cyw.core-wlan cyw.core-up? 0= abort" cyw.up: WLAN core not up"
    .word XT_CYWDOTCOREMINUSWLAN, XT_CYWDOTCOREMINUSUPQ, XT_ZEROEQUAL
    STRING "cyw.up: WLAN core not up"
    .word XT_QABORT
    # cyw.ht 0= abort" cyw.up: no HT clock"
    .word XT_CYWDOTHT, XT_ZEROEQUAL
    STRING "cyw.up: no HT clock"
    .word XT_QABORT
    # $20 cyw.sdiod cyw.sdio-int-host-mask + 4 cyw.bp!   \ I_HMB_FC_CHANGE (for BT)
    .word XT_DOLITERAL, 0x20, XT_CYWDOTSDIOD, XT_CYWDOTSDIOMINUSINTMINUSHOSTMINUSMASK, XT_PLUS, XT_FOUR, XT_CYWDOTBPBANG
    # $2020 cyw.spi.f-bus cyw.spi.irq-enable 2 cyw.spi!   \ F2_PACKET_AVAILABLE F1_INTR
    .word XT_DOLITERAL, 0x2020, XT_CYWDOTSPIDOTFMINUSBUS, XT_CYWDOTSPIDOTIRQMINUSENABLE, XT_TWO, XT_CYWDOTSPIBANG
    # $20 cyw.bp.f2-watermark cyw.bp.reg!
    .word XT_DOLITERAL, 0x20, XT_CYWDOTBPDOTF2MINUSWATERMARK, XT_CYWDOTBPDOTREGBANG
    # cyw.f2-ready 0= abort" cyw.up: F2 not ready (firmware not running)"
    .word XT_CYWDOTF2MINUSREADY, XT_ZEROEQUAL
    STRING "cyw.up: F2 not ready (firmware not running)"
    .word XT_QABORT
    # 0 cyw.bp.pull-up cyw.bp.reg!  cyw.bp.pull-up cyw.bp.reg@ drop   \ init_cyw43439:
    .word XT_ZERO, XT_CYWDOTBPDOTPULLMINUSUP, XT_CYWDOTBPDOTREGBANG, XT_CYWDOTBPDOTPULLMINUSUP, XT_CYWDOTBPDOTREGAT, XT_DROP
    # cyw.bp.ht-req cyw.bp.clock-csr cyw.bp.reg!   \ pulls off, HT
    .word XT_CYWDOTBPDOTHTMINUSREQ, XT_CYWDOTBPDOTCLOCKMINUSCSR, XT_CYWDOTBPDOTREGBANG
    # cyw.ht 0= abort" cyw.up: no HT clock after HT request"
    .word XT_CYWDOTHT, XT_ZEROEQUAL
    STRING "cyw.up: no HT clock after HT request"
    .word XT_QABORT
    # true cyw.running ! ;
    .word XT_TRUE, XT_CYWDOTRUNNING, XT_STORE, XT_EXIT
END LPARENCYWDOTUPRPAREN
# =====================================================================================
# : cyw.up ( -- )   \ power up the chip and start the Wi-Fi firmware; throws on failure
# =====================================================================================
COLON "cyw.up", CYWDOTUP /* ( -- ) power up the chip and start the Wi-Fi firmware; throws on failure */
    # ['] (cyw.up) cyw.locked ;
    .word XT_DOXLITERAL, XT_LPARENCYWDOTUPRPAREN, XT_CYWDOTLOCKED, XT_EXIT
END CYWDOTUP
# ================================================================================
# : cyw.up? ( -- f )   \ chip up and the Wi-Fi firmware running?
# ================================================================================
COLON "cyw.up?", CYWDOTUPQ /* ( -- f ) chip up and the Wi-Fi firmware running? */
    # cyw.running @ 0= if false exit then
    .word XT_CYWDOTRUNNING, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FALSE, XT_FINISH
1:
    # cyw.spi.f-bus cyw.spi.bus-status 4 cyw.spi@ cyw.spi.f2-rx-ready and 0<> ;
    .word XT_CYWDOTSPIDOTFMINUSBUS, XT_CYWDOTSPIDOTBUSMINUSSTATUS, XT_FOUR, XT_CYWDOTSPIAT, XT_CYWDOTSPIDOTF2MINUSRXMINUSREADY, XT_AND, XT_NOTZEROEQUAL, XT_EXIT
END CYWDOTUPQ

# --- cyw.bt: Bluetooth core -----------------------------------------------
# embassy bluetooth.rs init_bluetooth / hci_write / handle_irq (consts.rs)

# ================================================================================
# $19000000 constant cyw.bt.base   \ BT core address space on the backplane
# ================================================================================
CONSTANT "cyw.bt.base", CYWDOTBTDOTBASE, 0x19000000
END CYWDOTBTDOTBASE
# ================================================================================
# $18000c7c constant cyw.bt.ctrl   \ BT -> host status
# ================================================================================
CONSTANT "cyw.bt.ctrl", CYWDOTBTDOTCTRL, 0x18000C7C
END CYWDOTBTDOTCTRL
# ================================================================================
# $18000d6c constant cyw.bt.host-ctrl   \ host -> BT control
# ================================================================================
CONSTANT "cyw.bt.host-ctrl", CYWDOTBTDOTHOSTMINUSCTRL, 0x18000D6C
END CYWDOTBTDOTHOSTMINUSCTRL
# ================================================================================
# $18000d68 constant cyw.bt.wlan-ram   \ chip RAM address of the ring buffers
# ================================================================================
CONSTANT "cyw.bt.wlan-ram", CYWDOTBTDOTWLANMINUSRAM, 0x18000D68
END CYWDOTBTDOTWLANMINUSRAM
# ================================================================================
# 1 #24 lshift constant cyw.bt.fw-rdy   \ in cyw.bt.ctrl
# ================================================================================
CONSTANT "cyw.bt.fw-rdy", CYWDOTBTDOTFWMINUSRDY, 0x1000000
END CYWDOTBTDOTFWMINUSRDY
# ================================================================================
# 1  8 lshift constant cyw.bt.awake   \ in cyw.bt.ctrl
# ================================================================================
CONSTANT "cyw.bt.awake", CYWDOTBTDOTAWAKE, 0x100
END CYWDOTBTDOTAWAKE
# ================================================================================
# 1 #24 lshift constant cyw.bt.sw-rdy   \ in cyw.bt.host-ctrl
# ================================================================================
CONSTANT "cyw.bt.sw-rdy", CYWDOTBTDOTSWMINUSRDY, 0x1000000
END CYWDOTBTDOTSWMINUSRDY
# ================================================================================
# 1 #17 lshift constant cyw.bt.wake-req   \ in cyw.bt.host-ctrl
# ================================================================================
CONSTANT "cyw.bt.wake-req", CYWDOTBTDOTWAKEMINUSREQ, 0x20000
END CYWDOTBTDOTWAKEMINUSREQ
# ===================================================================================
# 2           constant cyw.bt.data-valid   \ in cyw.bt.host-ctrl, toggled per message
# ===================================================================================
CONSTANT "cyw.bt.data-valid", CYWDOTBTDOTDATAMINUSVALID, 0x2
END CYWDOTBTDOTDATAMINUSVALID
# ================================================================================
# $20 constant cyw.sdio-int-status   \ in cyw.sdiod; bit $20 I_HMB_FC_CHANGE
# ================================================================================
CONSTANT "cyw.sdio-int-status", CYWDOTSDIOMINUSINTMINUSSTATUS, 0x20
END CYWDOTSDIOMINUSINTMINUSSTATUS

# =========================================================================================
# : cyw.bt.version ( -- c-addr u )  s" 43439A0_btfw.bin" cyw.blob drop  dup 1+ swap c@ 1- ;
# =========================================================================================
COLON "cyw.bt.version", CYWDOTBTDOTVERSION /* ( -- c-addr u ) */
/*
   BT firmware file: <len> version string <1 byte>, then records
   <n> <addr hi> <addr lo> <type> <n data bytes>   until n = 0
   type 0 data, 4 extended address (upper 16 bits)
*/
STRING "43439A0_btfw.bin"
.word XT_CYWDOTBLOB, XT_DROP, XT_DUP, XT_1PLUS, XT_SWAP, XT_CFETCH, XT_1MINUS, XT_EXIT
END CYWDOTBTDOTVERSION
# ================================================================================
# variable cyw.bt.p
# ================================================================================
VARIABLE "cyw.bt.p", CYWDOTBTDOTP
END CYWDOTBTDOTP
# ================================================================================
# variable cyw.bt.hi
# ================================================================================
VARIABLE "cyw.bt.hi", CYWDOTBTDOTHI
END CYWDOTBTDOTHI
# ================================================================================
# variable cyw.bt.n
# ================================================================================
VARIABLE "cyw.bt.n", CYWDOTBTDOTN
END CYWDOTBTDOTN
# ================================================================================
# variable cyw.bt.a
# ================================================================================
VARIABLE "cyw.bt.a", CYWDOTBTDOTA
END CYWDOTBTDOTA
# ================================================================================
# variable cyw.bt.src
# ================================================================================
VARIABLE "cyw.bt.src", CYWDOTBTDOTSRC
END CYWDOTBTDOTSRC
# ================================================================================
# : cyw.bt.byte ( -- c )  cyw.bt.p @ c@  1 cyw.bt.p +! ;
# ================================================================================
COLON "cyw.bt.byte", CYWDOTBTDOTBYTE /* ( -- c ) */
.word XT_CYWDOTBTDOTP, XT_FETCH, XT_CFETCH, XT_ONE, XT_CYWDOTBTDOTP, XT_PLUSSTORE, XT_EXIT
END CYWDOTBTDOTBYTE
# ================================================================================
# : cyw.bt.next ( -- type )   \ read a record header, skip its data
# ================================================================================
COLON "cyw.bt.next", CYWDOTBTDOTNEXT /* ( -- type ) read a record header, skip its data */
    # cyw.bt.byte cyw.bt.n !  cyw.bt.byte 8 lshift cyw.bt.byte or cyw.bt.a !
    .word XT_CYWDOTBTDOTBYTE, XT_CYWDOTBTDOTN, XT_STORE, XT_CYWDOTBTDOTBYTE, XT_DOLITERAL, 0x8, XT_LSHIFT, XT_CYWDOTBTDOTBYTE, XT_OR, XT_CYWDOTBTDOTA, XT_STORE
    # cyw.bt.byte  cyw.bt.p @ cyw.bt.src !  cyw.bt.n @ cyw.bt.p +! ;
    .word XT_CYWDOTBTDOTBYTE, XT_CYWDOTBTDOTP, XT_FETCH, XT_CYWDOTBTDOTSRC, XT_STORE, XT_CYWDOTBTDOTN, XT_FETCH, XT_CYWDOTBTDOTP, XT_PLUSSTORE, XT_EXIT
END CYWDOTBTDOTNEXT

# ================================================================================
# #66 nvariable cyw.bt.buf
# ================================================================================
NVARIABLE "cyw.bt.buf", CYWDOTBTDOTBUF, 66
/*
   n bytes to an unaligned chip address: whole words, the bytes around the
   record kept from what the chip holds (as embassy)
*/
END CYWDOTBTDOTBUF
# ================================================================================
# variable cyw.bt.start
# ================================================================================
VARIABLE "cyw.bt.start", CYWDOTBTDOTSTART
END CYWDOTBTDOTSTART
# ================================================================================
# variable cyw.bt.pre
# ================================================================================
VARIABLE "cyw.bt.pre", CYWDOTBTDOTPRE
END CYWDOTBTDOTPRE
# ================================================================================
# variable cyw.bt.tot
# ================================================================================
VARIABLE "cyw.bt.tot", CYWDOTBTDOTTOT
END CYWDOTBTDOTTOT
# ================================================================================
# : cyw.bt.rec ( dest src n -- )
# ================================================================================
COLON "cyw.bt.rec", CYWDOTBTDOTREC /* ( dest src n -- ) */
    # rot dup 3 and cyw.bt.pre !  -4 and cyw.bt.start !
    .word XT_ROT, XT_DUP, XT_DOLITERAL, 0x3, XT_AND, XT_CYWDOTBTDOTPRE, XT_STORE, XT_DOLITERAL, 0xFFFFFFFC, XT_AND, XT_CYWDOTBTDOTSTART, XT_STORE
    # dup cyw.bt.pre @ + cyw.bt.tot !
    .word XT_DUP, XT_CYWDOTBTDOTPRE, XT_FETCH, XT_PLUS, XT_CYWDOTBTDOTTOT, XT_STORE
    # cyw.bt.pre @ if  cyw.bt.start @ 4 cyw.bp@ cyw.bt.buf !  then
    .word XT_CYWDOTBTDOTPRE, XT_FETCH, XT_DOCONDBRANCH, 1f, XT_CYWDOTBTDOTSTART, XT_FETCH, XT_FOUR, XT_CYWDOTBPAT, XT_CYWDOTBTDOTBUF, XT_STORE
1:
    # cyw.bt.tot @ 3 and if
    .word XT_CYWDOTBTDOTTOT, XT_FETCH, XT_DOLITERAL, 0x3, XT_AND, XT_DOCONDBRANCH, 2f
    # cyw.bt.tot @ -4 and  dup cyw.bt.start @ + 4 cyw.bp@  swap cyw.bt.buf + !  then
    .word XT_CYWDOTBTDOTTOT, XT_FETCH, XT_DOLITERAL, 0xFFFFFFFC, XT_AND, XT_DUP, XT_CYWDOTBTDOTSTART, XT_FETCH, XT_PLUS, XT_FOUR, XT_CYWDOTBPAT, XT_SWAP, XT_CYWDOTBTDOTBUF, XT_PLUS, XT_STORE
2:
    # >r cyw.bt.buf cyw.bt.pre @ + r> move
    .word XT_TO_R, XT_CYWDOTBTDOTBUF, XT_CYWDOTBTDOTPRE, XT_FETCH, XT_PLUS, XT_R_FROM, XT_MOVE
    # cyw.bt.buf cyw.bt.start @ cyw.bt.tot @ 3 + -4 and cyw.bp.write ;
    .word XT_CYWDOTBTDOTBUF, XT_CYWDOTBTDOTSTART, XT_FETCH, XT_CYWDOTBTDOTTOT, XT_FETCH, XT_DOLITERAL, 0x3, XT_PLUS, XT_DOLITERAL, 0xFFFFFFFC, XT_AND, XT_CYWDOTBPDOTWRITE, XT_EXIT
END CYWDOTBTDOTREC

# ================================================================================
# : cyw.bt.fw ( -- records )   \ write the BT firmware records into the BT core
# ================================================================================
COLON "cyw.bt.fw", CYWDOTBTDOTFW /* ( -- records ) write the BT firmware records into the BT core */
    # s" 43439A0_btfw.bin" cyw.blob drop  dup c@ + 2 + cyw.bt.p !  0 cyw.bt.hi !  0
    STRING "43439A0_btfw.bin"
    .word XT_CYWDOTBLOB, XT_DROP, XT_DUP, XT_CFETCH, XT_PLUS, XT_TWO, XT_PLUS, XT_CYWDOTBTDOTP, XT_STORE, XT_ZERO, XT_CYWDOTBTDOTHI, XT_STORE, XT_ZERO
    # begin cyw.bt.next cyw.bt.n @ while
1:  .word XT_CYWDOTBTDOTNEXT, XT_CYWDOTBTDOTN, XT_FETCH, XT_DOCONDBRANCH, 2f
    # dup 4 = if  cyw.bt.src @ dup c@ 8 lshift swap 1+ c@ or cyw.bt.hi !  then
    .word XT_DUP, XT_FOUR, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_CYWDOTBTDOTSRC, XT_FETCH, XT_DUP, XT_CFETCH, XT_DOLITERAL, 0x8, XT_LSHIFT, XT_SWAP, XT_1PLUS, XT_CFETCH, XT_OR, XT_CYWDOTBTDOTHI, XT_STORE
3:
    # 0= if  1+  cyw.bt.hi @ #16 lshift cyw.bt.a @ + cyw.bt.base +
    .word XT_ZEROEQUAL, XT_DOCONDBRANCH, 4f, XT_1PLUS, XT_CYWDOTBTDOTHI, XT_FETCH, XT_DOLITERAL, 0x10, XT_LSHIFT, XT_CYWDOTBTDOTA, XT_FETCH, XT_PLUS, XT_CYWDOTBTDOTBASE, XT_PLUS
           # cyw.bt.src @ cyw.bt.n @ cyw.bt.rec  then
           .word XT_CYWDOTBTDOTSRC, XT_FETCH, XT_CYWDOTBTDOTN, XT_FETCH, XT_CYWDOTBTDOTREC
4:
    # repeat drop ;
    .word XT_DOBRANCH, 1b
2:  .word XT_DROP, XT_EXIT
END CYWDOTBTDOTFW

# ================================================================================
# variable cyw.bt.hc   \ host copy of cyw.bt.host-ctrl
# ================================================================================
VARIABLE "cyw.bt.hc", CYWDOTBTDOTHC
END CYWDOTBTDOTHC
# ================================================================================
# : cyw.bt.hc! ( x -- )  dup cyw.bt.hc !  cyw.bt.host-ctrl 4 cyw.bp! ;
# ================================================================================
COLON "cyw.bt.hc!", CYWDOTBTDOTHCBANG /* ( x -- ) */
.word XT_DUP, XT_CYWDOTBTDOTHC, XT_STORE, XT_CYWDOTBTDOTHOSTMINUSCTRL, XT_FOUR, XT_CYWDOTBPBANG, XT_EXIT
END CYWDOTBTDOTHCBANG
# ================================================================================
# : cyw.bt.toggle ( -- )  cyw.bt.hc @ cyw.bt.data-valid xor cyw.bt.hc! ;
# ================================================================================
COLON "cyw.bt.toggle", CYWDOTBTDOTTOGGLE /* ( -- ) */
.word XT_CYWDOTBTDOTHC, XT_FETCH, XT_CYWDOTBTDOTDATAMINUSVALID, XT_XOR, XT_CYWDOTBTDOTHCBANG, XT_EXIT
END CYWDOTBTDOTTOGGLE
# ================================================================================
# : cyw.bt.wait ( mask -- f )   \ wait for a bit in cyw.bt.ctrl, up to 300 ms
# ================================================================================
COLON "cyw.bt.wait", CYWDOTBTDOTWAIT /* ( mask -- f ) wait for a bit in cyw.bt.ctrl, up to 300 ms */
    # #300 0 do  cyw.bt.ctrl 4 cyw.bp@ over and if drop unloop true exit then  1 ms
    .word XT_DOLITERAL, 0x12C, XT_ZERO, XT_DODO
1:  .word XT_CYWDOTBTDOTCTRL, XT_FOUR, XT_CYWDOTBPAT, XT_OVER, XT_AND, XT_DOCONDBRANCH, 2f, XT_DROP, XT_UNLOOP, XT_TRUE, XT_FINISH
2:  .word XT_ONE, XT_MS
    # loop  drop false ;
    .word XT_DOLOOP, 1b, XT_DROP, XT_FALSE, XT_EXIT
END CYWDOTBTDOTWAIT

# ================================================================================
# variable cyw.bt.ring
# ================================================================================
VARIABLE "cyw.bt.ring", CYWDOTBTDOTRING
/*
   rings in chip RAM at cyw.bt.ring: host->BT buffer +0, BT->host +$1000
   ($1000 bytes each); pointers +$2000 h2b in, +$2004 h2b out,
   +$2008 b2h in, +$200C b2h out. Packet: header word = len | type << 24,
   payload in whole words.
*/
END CYWDOTBTDOTRING
# ================================================================================
# variable cyw.bt.wp
# ================================================================================
VARIABLE "cyw.bt.wp", CYWDOTBTDOTWP
END CYWDOTBTDOTWP
# ================================================================================
# variable cyw.bt.rp
# ================================================================================
VARIABLE "cyw.bt.rp", CYWDOTBTDOTRP
END CYWDOTBTDOTRP
# ================================================================================
# : cyw.bt.ring+ ( off -- addr )  cyw.bt.ring @ + ;
# ================================================================================
COLON "cyw.bt.ring+", CYWDOTBTDOTRINGPLUS /* ( off -- addr ) */
.word XT_CYWDOTBTDOTRING, XT_FETCH, XT_PLUS, XT_EXIT
END CYWDOTBTDOTRINGPLUS
# ================================================================================
# : cyw.bt.rings ( -- f )   \ ring address from the chip, pointers zeroed
# ================================================================================
COLON "cyw.bt.rings", CYWDOTBTDOTRINGS /* ( -- f ) ring address from the chip, pointers zeroed */
    # cyw.bt.wlan-ram 4 cyw.bp@ dup cyw.bt.ring !  0= if false exit then
    .word XT_CYWDOTBTDOTWLANMINUSRAM, XT_FOUR, XT_CYWDOTBPAT, XT_DUP, XT_CYWDOTBTDOTRING, XT_STORE, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FALSE, XT_FINISH
1:
    # $2010 $2000 do  0 i cyw.bt.ring+ 4 cyw.bp!  4 +loop
    .word XT_DOLITERAL, 0x2010, XT_DOLITERAL, 0x2000, XT_DODO
2:  .word XT_ZERO, XT_I, XT_CYWDOTBTDOTRINGPLUS, XT_FOUR, XT_CYWDOTBPBANG, XT_FOUR, XT_DOPLUSLOOP, 2b
    # 0 cyw.bt.wp !  0 cyw.bt.rp !  true ;
    .word XT_ZERO, XT_CYWDOTBTDOTWP, XT_STORE, XT_ZERO, XT_CYWDOTBTDOTRP, XT_STORE, XT_TRUE, XT_EXIT
END CYWDOTBTDOTRINGS

# ================================================================================
# : (cyw.bt.up) ( -- )
# ================================================================================
COLON "(cyw.bt.up)", LPARENCYWDOTBTDOTUPRPAREN /* ( -- ) */
    # 3 cyw.bt.base $640894 + 4 cyw.bp!  2 ms   \ BT2WLAN_PWRUP_WAKE
    .word XT_DOLITERAL, 0x3, XT_CYWDOTBTDOTBASE, XT_DOLITERAL, 0x640894, XT_PLUS, XT_FOUR, XT_CYWDOTBPBANG, XT_TWO, XT_MS
    # ." BT fw " cyw.bt.version type cr
    STRING "BT fw "
    .word XT_TYPE, XT_CYWDOTBTDOTVERSION, XT_TYPE, XT_CR
    # tick@ >r cyw.bt.fw tick@ r> -  swap . ." records, " #1000 / . ." ms" cr
    .word XT_TICKFETCH, XT_TO_R, XT_CYWDOTBTDOTFW, XT_TICKFETCH, XT_R_FROM, XT_MINUS, XT_SWAP, XT_DOT
    STRING "records, "
    .word XT_TYPE, XT_DOLITERAL, 0x3E8, XT_SLASH, XT_DOT
    STRING "ms"
    .word XT_TYPE, XT_CR
    # cyw.bt.fw-rdy cyw.bt.wait 0= abort" cyw.bt.up: BT firmware not ready"
    .word XT_CYWDOTBTDOTFWMINUSRDY, XT_CYWDOTBTDOTWAIT, XT_ZEROEQUAL
    STRING "cyw.bt.up: BT firmware not ready"
    .word XT_QABORT
    # cyw.bt.rings 0= abort" cyw.bt.up: no ring address"
    .word XT_CYWDOTBTDOTRINGS, XT_ZEROEQUAL
    STRING "cyw.bt.up: no ring address"
    .word XT_QABORT
    # cyw.bt.awake cyw.bt.wait 0= abort" cyw.bt.up: BT not awake"
    .word XT_CYWDOTBTDOTAWAKE, XT_CYWDOTBTDOTWAIT, XT_ZEROEQUAL
    STRING "cyw.bt.up: BT not awake"
    .word XT_QABORT
    # 0 cyw.bt.hc !  cyw.bt.sw-rdy cyw.bt.hc!  cyw.bt.toggle ;
    .word XT_ZERO, XT_CYWDOTBTDOTHC, XT_STORE, XT_CYWDOTBTDOTSWMINUSRDY, XT_CYWDOTBTDOTHCBANG, XT_CYWDOTBTDOTTOGGLE, XT_EXIT
END LPARENCYWDOTBTDOTUPRPAREN
# ================================================================================
# : cyw.bt.up ( -- )   \ BT firmware and rings, after cyw.up; throws on failure
# ================================================================================
COLON "cyw.bt.up", CYWDOTBTDOTUP /* ( -- ) BT firmware and rings, after cyw.up; throws on failure */
    # ['] (cyw.bt.up) cyw.locked ;
    .word XT_DOXLITERAL, XT_LPARENCYWDOTBTDOTUPRPAREN, XT_CYWDOTLOCKED, XT_EXIT
END CYWDOTBTDOTUP

# ================================================================================
# : cyw.bt.wake ( -- f )   \ embassy bt_bus_request: WAKE_BT, wait for BT_AWAKE
# ================================================================================
COLON "cyw.bt.wake", CYWDOTBTDOTWAKE /* ( -- f ) embassy bt_bus_request: WAKE_BT, wait for BT_AWAKE */
    # cyw.bt.hc @ cyw.bt.wake-req or  dup cyw.bt.hc @ <> if cyw.bt.hc! else drop then
    .word XT_CYWDOTBTDOTHC, XT_FETCH, XT_CYWDOTBTDOTWAKEMINUSREQ, XT_OR, XT_DUP, XT_CYWDOTBTDOTHC, XT_FETCH, XT_NOTEQUAL, XT_DOCONDBRANCH, 1f, XT_CYWDOTBTDOTHCBANG, XT_DOBRANCH, 2f
1:  .word XT_DROP
2:
    # cyw.bt.awake cyw.bt.wait ;
    .word XT_CYWDOTBTDOTAWAKE, XT_CYWDOTBTDOTWAIT, XT_EXIT
END CYWDOTBTDOTWAKE
# ===================================================================================
# : cyw.bt.room ( -- n )  $2004 cyw.bt.ring+ 4 cyw.bp@  cyw.bt.wp @ 4 + -  $fff and ;
# ===================================================================================
COLON "cyw.bt.room", CYWDOTBTDOTROOM /* ( -- n ) */
.word XT_DOLITERAL, 0x2004, XT_CYWDOTBTDOTRINGPLUS, XT_FOUR, XT_CYWDOTBPAT, XT_CYWDOTBTDOTWP, XT_FETCH, XT_FOUR, XT_PLUS, XT_MINUS, XT_DOLITERAL, 0xFFF, XT_AND, XT_EXIT
END CYWDOTBTDOTROOM
# =================================================================================
# : cyw.bt.w! ( x -- )   \ a word into the host->BT ring, advance the write pointer
# =================================================================================
COLON "cyw.bt.w!", CYWDOTBTDOTWBANG /* ( x -- ) a word into the host->BT ring, advance the write pointer */
    # cyw.bt.wp @ cyw.bt.ring+ 4 cyw.bp!  cyw.bt.wp @ 4 + $fff and cyw.bt.wp ! ;
    .word XT_CYWDOTBTDOTWP, XT_FETCH, XT_CYWDOTBTDOTRINGPLUS, XT_FOUR, XT_CYWDOTBPBANG, XT_CYWDOTBTDOTWP, XT_FETCH, XT_FOUR, XT_PLUS, XT_DOLITERAL, 0xFFF, XT_AND, XT_CYWDOTBTDOTWP, XT_STORE, XT_EXIT
END CYWDOTBTDOTWBANG

# ================================================================================
# : cyw.bt.send ( addr len type -- f )   \ one packet into the host->BT ring
# ================================================================================
COLON "cyw.bt.send", CYWDOTBTDOTSEND /* ( addr len type -- f ) one packet into the host->BT ring */
    # cyw.bt.wake 0= if drop 2drop ." BT wake failed" cr false exit then
    .word XT_CYWDOTBTDOTWAKE, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_2DROP
    STRING "BT wake failed"
    .word XT_TYPE, XT_CR, XT_FALSE, XT_FINISH
1:
    # over 3 + -4 and 4 + cyw.bt.room > if drop 2drop ." ring full" cr false exit then
    .word XT_OVER, XT_DOLITERAL, 0x3, XT_PLUS, XT_DOLITERAL, 0xFFFFFFFC, XT_AND, XT_FOUR, XT_PLUS, XT_CYWDOTBTDOTROOM, XT_GREATER, XT_DOCONDBRANCH, 2f, XT_DROP, XT_2DROP
    STRING "ring full"
    .word XT_TYPE, XT_CR, XT_FALSE, XT_FINISH
2:
    # #24 lshift over or cyw.bt.w!
    .word XT_DOLITERAL, 0x18, XT_LSHIFT, XT_OVER, XT_OR, XT_CYWDOTBTDOTWBANG
    # 3 + -4 and 0 ?do  dup i + @ cyw.bt.w!  4 +loop drop
    .word XT_DOLITERAL, 0x3, XT_PLUS, XT_DOLITERAL, 0xFFFFFFFC, XT_AND, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
4:  .word XT_DUP, XT_I, XT_PLUS, XT_FETCH, XT_CYWDOTBTDOTWBANG, XT_FOUR, XT_DOPLUSLOOP, 4b
3:  .word XT_DROP
    # cyw.bt.wp @ $2000 cyw.bt.ring+ 4 cyw.bp!  cyw.bt.toggle  true ;
    .word XT_CYWDOTBTDOTWP, XT_FETCH, XT_DOLITERAL, 0x2000, XT_CYWDOTBTDOTRINGPLUS, XT_FOUR, XT_CYWDOTBPBANG, XT_CYWDOTBTDOTTOGGLE, XT_TRUE, XT_EXIT
END CYWDOTBTDOTSEND

# ================================================================================
# #64 nvariable cyw.bt.rx
# ================================================================================
NVARIABLE "cyw.bt.rx", CYWDOTBTDOTRX, 64
END CYWDOTBTDOTRX
# ================================================================================
# variable cyw.bt.rx#
# ================================================================================
VARIABLE "cyw.bt.rx#", CYWDOTBTDOTRXHASH
END CYWDOTBTDOTRXHASH
# ================================================================================
# variable cyw.bt.rxtype
# ================================================================================
VARIABLE "cyw.bt.rxtype", CYWDOTBTDOTRXTYPE
END CYWDOTBTDOTRXTYPE
# ================================================================================
# : cyw.bt.avail ( -- n )  $2008 cyw.bt.ring+ 4 cyw.bp@  cyw.bt.rp @ -  $fff and ;
# ================================================================================
COLON "cyw.bt.avail", CYWDOTBTDOTAVAIL /* ( -- n ) */
.word XT_DOLITERAL, 0x2008, XT_CYWDOTBTDOTRINGPLUS, XT_FOUR, XT_CYWDOTBPAT, XT_CYWDOTBTDOTRP, XT_FETCH, XT_MINUS, XT_DOLITERAL, 0xFFF, XT_AND, XT_EXIT
END CYWDOTBTDOTAVAIL
# ================================================================================
# : cyw.bt.r@ ( -- x )
# ================================================================================
COLON "cyw.bt.r@", CYWDOTBTDOTRAT /* ( -- x ) */
    # cyw.bt.rp @ $1000 + cyw.bt.ring+ 4 cyw.bp@  cyw.bt.rp @ 4 + $fff and cyw.bt.rp ! ;
    .word XT_CYWDOTBTDOTRP, XT_FETCH, XT_DOLITERAL, 0x1000, XT_PLUS, XT_CYWDOTBTDOTRINGPLUS, XT_FOUR, XT_CYWDOTBPAT, XT_CYWDOTBTDOTRP, XT_FETCH, XT_FOUR, XT_PLUS, XT_DOLITERAL, 0xFFF, XT_AND, XT_CYWDOTBTDOTRP, XT_STORE, XT_EXIT
END CYWDOTBTDOTRAT
# ================================================================================
# : cyw.bt.fc-ack ( -- )   \ clear I_HMB_FC_CHANGE, as embassy
# ================================================================================
COLON "cyw.bt.fc-ack", CYWDOTBTDOTFCMINUSACK /* ( -- ) clear I_HMB_FC_CHANGE, as embassy */
    # cyw.sdiod cyw.sdio-int-status + 4 cyw.bp@ $20 and
    .word XT_CYWDOTSDIOD, XT_CYWDOTSDIOMINUSINTMINUSSTATUS, XT_PLUS, XT_FOUR, XT_CYWDOTBPAT, XT_DOLITERAL, 0x20, XT_AND
    # ?dup if cyw.sdiod cyw.sdio-int-status + 4 cyw.bp! then ;
    .word XT_QDUP, XT_DOCONDBRANCH, 1f, XT_CYWDOTSDIOD, XT_CYWDOTSDIOMINUSINTMINUSSTATUS, XT_PLUS, XT_FOUR, XT_CYWDOTBPBANG
1:  .word XT_EXIT
END CYWDOTBTDOTFCMINUSACK
# ================================================================================
# : cyw.bt.recv ( -- f )   \ one packet from the BT->host ring into cyw.bt.rx
# ================================================================================
COLON "cyw.bt.recv", CYWDOTBTDOTRECV /* ( -- f ) one packet from the BT->host ring into cyw.bt.rx */
    # cyw.bt.fc-ack  cyw.bt.avail 0= if false exit then
    .word XT_CYWDOTBTDOTFCMINUSACK, XT_CYWDOTBTDOTAVAIL, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FALSE, XT_FINISH
1:
    # cyw.bt.r@ dup $ffffff and cyw.bt.rx# !  #24 rshift cyw.bt.rxtype !
    .word XT_CYWDOTBTDOTRAT, XT_DUP, XT_DOLITERAL, 0xFFFFFF, XT_AND, XT_CYWDOTBTDOTRXHASH, XT_STORE, XT_DOLITERAL, 0x18, XT_RSHIFT, XT_CYWDOTBTDOTRXTYPE, XT_STORE
    # cyw.bt.rx# @ #256 > if ." packet too long: " cyw.bt.rx# @ . cr false exit then
    .word XT_CYWDOTBTDOTRXHASH, XT_FETCH, XT_DOLITERAL, 0x100, XT_GREATER, XT_DOCONDBRANCH, 2f
    STRING "packet too long: "
    .word XT_TYPE, XT_CYWDOTBTDOTRXHASH, XT_FETCH, XT_DOT, XT_CR, XT_FALSE, XT_FINISH
2:
    # cyw.bt.rx# @ 3 + -4 and 0 ?do  cyw.bt.r@ cyw.bt.rx i + !  4 +loop
    .word XT_CYWDOTBTDOTRXHASH, XT_FETCH, XT_DOLITERAL, 0x3, XT_PLUS, XT_DOLITERAL, 0xFFFFFFFC, XT_AND, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
4:  .word XT_CYWDOTBTDOTRAT, XT_CYWDOTBTDOTRX, XT_I, XT_PLUS, XT_STORE, XT_FOUR, XT_DOPLUSLOOP, 4b
3:
    # cyw.bt.rp @ $200C cyw.bt.ring+ 4 cyw.bp!  cyw.bt.toggle  true ;
    .word XT_CYWDOTBTDOTRP, XT_FETCH, XT_DOLITERAL, 0x200C, XT_CYWDOTBTDOTRINGPLUS, XT_FOUR, XT_CYWDOTBPBANG, XT_CYWDOTBTDOTTOGGLE, XT_TRUE, XT_EXIT
END CYWDOTBTDOTRECV

# ================================================================================
# #16 nvariable cyw.hci.pkt
# ================================================================================
NVARIABLE "cyw.hci.pkt", CYWDOTHCIDOTPKT, 16
/*
   --- cyw.hci: HCI packets -------------------------------------------------
   command:  opcode plen cyw.hci.cmd  <parameters with cyw.hci.b, cyw.hci.w,>
   cyw.hci.send
*/
END CYWDOTHCIDOTPKT
# ================================================================================
# variable cyw.hci.n
# ================================================================================
VARIABLE "cyw.hci.n", CYWDOTHCIDOTN
END CYWDOTHCIDOTN
# ================================================================================
# : cyw.hci.b, ( c -- )  cyw.hci.pkt cyw.hci.n @ + c!  1 cyw.hci.n +! ;
# ================================================================================
COLON "cyw.hci.b,", CYWDOTHCIDOTBCOMMA /* ( c -- ) */
.word XT_CYWDOTHCIDOTPKT, XT_CYWDOTHCIDOTN, XT_FETCH, XT_PLUS, XT_CSTORE, XT_ONE, XT_CYWDOTHCIDOTN, XT_PLUSSTORE, XT_EXIT
END CYWDOTHCIDOTBCOMMA
# ================================================================================
# : cyw.hci.w, ( u -- )  dup cyw.hci.b,  8 rshift cyw.hci.b, ;
# ================================================================================
COLON "cyw.hci.w,", CYWDOTHCIDOTWCOMMA /* ( u -- ) */
.word XT_DUP, XT_CYWDOTHCIDOTBCOMMA, XT_DOLITERAL, 0x8, XT_RSHIFT, XT_CYWDOTHCIDOTBCOMMA, XT_EXIT
END CYWDOTHCIDOTWCOMMA
# ================================================================================
# : cyw.hci.cmd ( opcode plen -- )  0 cyw.hci.n !  swap cyw.hci.w, cyw.hci.b, ;
# ================================================================================
COLON "cyw.hci.cmd", CYWDOTHCIDOTCMD /* ( opcode plen -- ) */
.word XT_ZERO, XT_CYWDOTHCIDOTN, XT_STORE, XT_SWAP, XT_CYWDOTHCIDOTWCOMMA, XT_CYWDOTHCIDOTBCOMMA, XT_EXIT
END CYWDOTHCIDOTCMD
# ======================================================================================
# : (cyw.hci.send) ( -- f )  cyw.hci.pkt cyw.hci.n @ 1 cyw.bt.send ;   \ type 1: command
# ======================================================================================
COLON "(cyw.hci.send)", LPARENCYWDOTHCIDOTSENDRPAREN /* ( -- f ) */
.word XT_CYWDOTHCIDOTPKT, XT_CYWDOTHCIDOTN, XT_FETCH, XT_ONE, XT_CYWDOTBTDOTSEND, XT_EXIT
END LPARENCYWDOTHCIDOTSENDRPAREN
# ================================================================================
# : cyw.hci.send ( -- f )  ['] (cyw.hci.send) cyw.locked ;
# ================================================================================
COLON "cyw.hci.send", CYWDOTHCIDOTSEND /* ( -- f ) */
.word XT_DOXLITERAL, XT_LPARENCYWDOTHCIDOTSENDRPAREN, XT_CYWDOTLOCKED, XT_EXIT
END CYWDOTHCIDOTSEND

# ================================================================================
# : cyw.hci.c. ( c -- )  0 <# # # #> type space ;
# ================================================================================
COLON "cyw.hci.c.", CYWDOTHCIDOTCDOT /* ( c -- ) */
.word XT_ZERO, XT_L_SHARP, XT_SHARP, XT_SHARP, XT_SHARP_G, XT_TYPE, XT_SPACE, XT_EXIT
END CYWDOTHCIDOTCDOT
# ================================================================================
# : cyw.hci.. ( -- )   \ print the received packet in hex
# ================================================================================
COLON "cyw.hci..", CYWDOTHCIDOTDOT /* ( -- ) print the received packet in hex */
    # ." type " cyw.bt.rxtype @ .  ." : "
    STRING "type "
    .word XT_TYPE, XT_CYWDOTBTDOTRXTYPE, XT_FETCH, XT_DOT
    STRING ": "
    .word XT_TYPE
    # base @ hex  cyw.bt.rx# @ 0 ?do cyw.bt.rx i + c@ cyw.hci.c. loop  base !  cr ;
    .word XT_BASE, XT_FETCH, XT_HEX, XT_CYWDOTBTDOTRXHASH, XT_FETCH, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_CYWDOTBTDOTRX, XT_I, XT_PLUS, XT_CFETCH, XT_CYWDOTHCIDOTCDOT, XT_DOLOOP, 2b
1:  .word XT_BASE, XT_STORE, XT_CR, XT_EXIT
END CYWDOTHCIDOTDOT
# ================================================================================
# : (cyw.hci.recv) ( ms -- f )
# ================================================================================
COLON "(cyw.hci.recv)", LPARENCYWDOTHCIDOTRECVRPAREN /* ( ms -- f ) */
    # 0 ?do  cyw.bt.recv if cyw.hci.. unloop true exit then  1 ms  loop
    .word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_CYWDOTBTDOTRECV, XT_DOCONDBRANCH, 3f, XT_CYWDOTHCIDOTDOT, XT_UNLOOP, XT_TRUE, XT_FINISH
3:  .word XT_ONE, XT_MS, XT_DOLOOP, 2b
1:
    # ." no reply" cr false ;
    STRING "no reply"
    .word XT_TYPE, XT_CR, XT_FALSE, XT_EXIT
END LPARENCYWDOTHCIDOTRECVRPAREN
# ================================================================================
# : cyw.hci.recv ( ms -- f )   \ wait for one packet and print it
# ================================================================================
COLON "cyw.hci.recv", CYWDOTHCIDOTRECV /* ( ms -- f ) wait for one packet and print it */
    # ['] (cyw.hci.recv) cyw.locked ;
    .word XT_DOXLITERAL, XT_LPARENCYWDOTHCIDOTRECVRPAREN, XT_CYWDOTLOCKED, XT_EXIT
END CYWDOTHCIDOTRECV
# ================================================================================
# : cyw.hci.reset ( -- f )  $0C03 0 cyw.hci.cmd cyw.hci.send ;
# ================================================================================
COLON "cyw.hci.reset", CYWDOTHCIDOTRESET /* ( -- f ) */
.word XT_DOLITERAL, 0xC03, XT_ZERO, XT_CYWDOTHCIDOTCMD, XT_CYWDOTHCIDOTSEND, XT_EXIT
END CYWDOTHCIDOTRESET

# ================================================================================
# : cyw.hci.s, ( addr len -- )  0 ?do  dup i + c@ cyw.hci.b,  loop drop ;
# ================================================================================
COLON "cyw.hci.s,", CYWDOTHCIDOTSCOMMA /* ( addr len -- ) */
.word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: .word XT_DUP, XT_I, XT_PLUS, XT_CFETCH, XT_CYWDOTHCIDOTBCOMMA, XT_DOLOOP, 2b
1: .word XT_DROP, XT_EXIT
END CYWDOTHCIDOTSCOMMA
# ================================================================================
# : cyw.hci.zeros, ( n -- )  0 ?do  0 cyw.hci.b,  loop ;
# ================================================================================
COLON "cyw.hci.zeros,", CYWDOTHCIDOTZEROSCOMMA /* ( n -- ) */
.word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: .word XT_ZERO, XT_CYWDOTHCIDOTBCOMMA, XT_DOLOOP, 2b
1: .word XT_EXIT
END CYWDOTHCIDOTZEROSCOMMA
# ===================================================================================
# : cyw.hci.status ( -- c )  cyw.bt.rx 5 + c@ ;   \ status byte of a Command Complete
# ===================================================================================
COLON "cyw.hci.status", CYWDOTHCIDOTSTATUS /* ( -- c ) */
.word XT_CYWDOTBTDOTRX, XT_DOLITERAL, 0x5, XT_PLUS, XT_CFETCH, XT_EXIT
END CYWDOTHCIDOTSTATUS
# =====================================================================================
# : cyw.hci.ok? ( -- f )   \ wait for the reply, print it: Command Complete, status 00?
# =====================================================================================
COLON "cyw.hci.ok?", CYWDOTHCIDOTOKQ /* ( -- f ) wait for the reply, print it: Command Complete, status 00? */
    # #500 cyw.hci.recv 0= if false exit then
    .word XT_DOLITERAL, 0x1F4, XT_CYWDOTHCIDOTRECV, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FALSE, XT_FINISH
1:
    # cyw.bt.rxtype @ 4 =  cyw.bt.rx c@ $0E = and  cyw.hci.status 0= and
    .word XT_CYWDOTBTDOTRXTYPE, XT_FETCH, XT_FOUR, XT_EQUAL, XT_CYWDOTBTDOTRX, XT_CFETCH, XT_DOLITERAL, 0xE, XT_EQUAL, XT_AND, XT_CYWDOTHCIDOTSTATUS, XT_ZEROEQUAL, XT_AND
    # dup 0= if ." command failed" cr then ;
    .word XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f
    STRING "command failed"
    .word XT_TYPE, XT_CR
2:  .word XT_EXIT
END CYWDOTHCIDOTOKQ
# =================================================================================
# : cyw.hci.done ( f -- f )   \ after a send: if it went out, wait for a good reply
# =================================================================================
COLON "cyw.hci.done", CYWDOTHCIDOTDONE /* ( f -- f ) after a send: if it went out, wait for a good reply */
    # if cyw.hci.ok? else false then ;
    .word XT_DOCONDBRANCH, 1f, XT_CYWDOTHCIDOTOKQ, XT_DOBRANCH, 2f
1:  .word XT_FALSE
2:  .word XT_EXIT
END CYWDOTHCIDOTDONE

# --- cyw.le: BLE advertising ----------------------------------------------
# Non-connectable advertising (ADV_NONCONN_IND) every 100 ms from a random
# static address; advertising data: flags + complete local name.

# ====================================================================================
# : cyw.le.random-addr ( -- f )   \ C0:FF:EE:A3:F0:42 (top bits 11: static), LSB first
# ====================================================================================
COLON "cyw.le.random-addr", CYWDOTLEDOTRANDOMMINUSADDR /* ( -- f ) C0:FF:EE:A3:F0:42 (top bits 11: static), LSB first */
    # $2005 6 cyw.hci.cmd
    .word XT_DOLITERAL, 0x2005, XT_DOLITERAL, 0x6, XT_CYWDOTHCIDOTCMD
    # $42 cyw.hci.b, $F0 cyw.hci.b, $A3 cyw.hci.b,
    .word XT_DOLITERAL, 0x42, XT_CYWDOTHCIDOTBCOMMA, XT_DOLITERAL, 0xF0, XT_CYWDOTHCIDOTBCOMMA, XT_DOLITERAL, 0xA3, XT_CYWDOTHCIDOTBCOMMA
    # $EE cyw.hci.b, $FF cyw.hci.b, $C0 cyw.hci.b,
    .word XT_DOLITERAL, 0xEE, XT_CYWDOTHCIDOTBCOMMA, XT_DOLITERAL, 0xFF, XT_CYWDOTHCIDOTBCOMMA, XT_DOLITERAL, 0xC0, XT_CYWDOTHCIDOTBCOMMA
    # cyw.hci.send ;
    .word XT_CYWDOTHCIDOTSEND, XT_EXIT
END CYWDOTLEDOTRANDOMMINUSADDR

# ================================================================================
# : cyw.le.adv-params ( -- f )
# ================================================================================
COLON "cyw.le.adv-params", CYWDOTLEDOTADVMINUSPARAMS /* ( -- f ) */
    # $2006 #15 cyw.hci.cmd
    .word XT_DOLITERAL, 0x2006, XT_DOLITERAL, 0xF, XT_CYWDOTHCIDOTCMD
    # $00A0 cyw.hci.w,  $00A0 cyw.hci.w,   \ interval min / max: 160 x 0.625 ms = 100 ms
    .word XT_DOLITERAL, 0xA0, XT_CYWDOTHCIDOTWCOMMA, XT_DOLITERAL, 0xA0, XT_CYWDOTHCIDOTWCOMMA
    # $03 cyw.hci.b,   \ ADV_NONCONN_IND
    .word XT_DOLITERAL, 0x3, XT_CYWDOTHCIDOTBCOMMA
    # $01 cyw.hci.b,   \ own address: random
    .word XT_DOLITERAL, 0x1, XT_CYWDOTHCIDOTBCOMMA
    # $00 cyw.hci.b,  6 cyw.hci.zeros,   \ peer address type / address (unused)
    .word XT_DOLITERAL, 0x0, XT_CYWDOTHCIDOTBCOMMA, XT_DOLITERAL, 0x6, XT_CYWDOTHCIDOTZEROSCOMMA
    # $07 cyw.hci.b,   \ channels 37, 38, 39
    .word XT_DOLITERAL, 0x7, XT_CYWDOTHCIDOTBCOMMA
    # $00 cyw.hci.b,   \ no filter
    .word XT_DOLITERAL, 0x0, XT_CYWDOTHCIDOTBCOMMA
    # cyw.hci.send ;
    .word XT_CYWDOTHCIDOTSEND, XT_EXIT
END CYWDOTLEDOTADVMINUSPARAMS

# ====================================================================================
# : cyw.le.adv-data ( -- f )   \ 31 bytes: flags, complete local name "AmForth", zeros
# ====================================================================================
COLON "cyw.le.adv-data", CYWDOTLEDOTADVMINUSDATA /* ( -- f ) 31 bytes: flags, complete local name "AmForth", zeros */
    # $2008 #32 cyw.hci.cmd
    .word XT_DOLITERAL, 0x2008, XT_DOLITERAL, 0x20, XT_CYWDOTHCIDOTCMD
    # #12 cyw.hci.b,   \ significant length
    .word XT_DOLITERAL, 0xC, XT_CYWDOTHCIDOTBCOMMA
    # 2 cyw.hci.b, $01 cyw.hci.b, $06 cyw.hci.b,   \ flags: LE general discoverable
    .word XT_TWO, XT_CYWDOTHCIDOTBCOMMA, XT_DOLITERAL, 0x1, XT_CYWDOTHCIDOTBCOMMA, XT_DOLITERAL, 0x6, XT_CYWDOTHCIDOTBCOMMA
    # 8 cyw.hci.b, $09 cyw.hci.b, s" AmForth" cyw.hci.s,   \ complete local name
    .word XT_DOLITERAL, 0x8, XT_CYWDOTHCIDOTBCOMMA, XT_DOLITERAL, 0x9, XT_CYWDOTHCIDOTBCOMMA
    STRING "AmForth"
    .word XT_CYWDOTHCIDOTSCOMMA
    # #19 cyw.hci.zeros,  cyw.hci.send ;
    .word XT_DOLITERAL, 0x13, XT_CYWDOTHCIDOTZEROSCOMMA, XT_CYWDOTHCIDOTSEND, XT_EXIT
END CYWDOTLEDOTADVMINUSDATA

# =========================================================================================
# : cyw.le.adv-enable ( f -- f )  $200A 1 cyw.hci.cmd  0<> 1 and cyw.hci.b,  cyw.hci.send ;
# =========================================================================================
COLON "cyw.le.adv-enable", CYWDOTLEDOTADVMINUSENABLE /* ( f -- f ) */
.word XT_DOLITERAL, 0x200A, XT_ONE, XT_CYWDOTHCIDOTCMD, XT_NOTZEROEQUAL, XT_ONE, XT_AND, XT_CYWDOTHCIDOTBCOMMA, XT_CYWDOTHCIDOTSEND, XT_EXIT
END CYWDOTLEDOTADVMINUSENABLE

# ================================================================================
# : cyw.le.adv-off ( -- f )
# ================================================================================
COLON "cyw.le.adv-off", CYWDOTLEDOTADVMINUSOFF /* ( -- f ) */
/*
   stop advertising; the controller answers 0C (Command Disallowed) when it
   is already off, so 00 and 0C both count (bt.md B6)
*/
    # false cyw.le.adv-enable 0= if false exit then
    .word XT_FALSE, XT_CYWDOTLEDOTADVMINUSENABLE, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FALSE, XT_FINISH
1:
    # #500 cyw.hci.recv 0= if false exit then
    .word XT_DOLITERAL, 0x1F4, XT_CYWDOTHCIDOTRECV, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_FALSE, XT_FINISH
2:
    # cyw.hci.status dup 0= swap $0C = or  dup 0= if ." command failed" cr then ;
    .word XT_CYWDOTHCIDOTSTATUS, XT_DUP, XT_ZEROEQUAL, XT_SWAP, XT_DOLITERAL, 0xC, XT_EQUAL, XT_OR, XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f
    STRING "command failed"
    .word XT_TYPE, XT_CR
3:  .word XT_EXIT
END CYWDOTLEDOTADVMINUSOFF

# ================================================================================
# : cyw.le.adv-on ( -- f )
# ================================================================================
COLON "cyw.le.adv-on", CYWDOTLEDOTADVMINUSON /* ( -- f ) */
/*
   address and parameters may not change while advertising: off first
*/
    # ." adv off:     "  cyw.le.adv-off 0= if false exit then
    STRING "adv off:     "
    .word XT_TYPE, XT_CYWDOTLEDOTADVMINUSOFF, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FALSE, XT_FINISH
1:
    # ." random addr: "  cyw.le.random-addr cyw.hci.done 0= if false exit then
    STRING "random addr: "
    .word XT_TYPE, XT_CYWDOTLEDOTRANDOMMINUSADDR, XT_CYWDOTHCIDOTDONE, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_FALSE, XT_FINISH
2:
    # ." adv params:  "  cyw.le.adv-params cyw.hci.done 0= if false exit then
    STRING "adv params:  "
    .word XT_TYPE, XT_CYWDOTLEDOTADVMINUSPARAMS, XT_CYWDOTHCIDOTDONE, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_FALSE, XT_FINISH
3:
    # ." adv data:    "  cyw.le.adv-data cyw.hci.done 0= if false exit then
    STRING "adv data:    "
    .word XT_TYPE, XT_CYWDOTLEDOTADVMINUSDATA, XT_CYWDOTHCIDOTDONE, XT_ZEROEQUAL, XT_DOCONDBRANCH, 4f, XT_FALSE, XT_FINISH
4:
    # ." adv enable:  "  true cyw.le.adv-enable cyw.hci.done ;
    STRING "adv enable:  "
    .word XT_TYPE, XT_TRUE, XT_CYWDOTLEDOTADVMINUSENABLE, XT_CYWDOTHCIDOTDONE, XT_EXIT
END CYWDOTLEDOTADVMINUSON

# ================================================================================
# #8 nvariable cyw.le.name   \ count byte, up to 29 bytes
# ================================================================================
NVARIABLE "cyw.le.name", CYWDOTLEDOTNAME, 8
/*
   Advertising data from any task: a name and manufacturer data, changed
   while advertising runs (cyw.le.adv-on first: demo does it). Silent; the
   packet has its own buffer, built, sent and answered with cyw.lock held,
   so cyw.hci.pkt (the operator's) is never touched. Data: flags, complete
   local name, manufacturer specific (company id, then the bytes): name and
   data together at most 22 bytes, else -24.
*/
END CYWDOTLEDOTNAME
# ================================================================================
# #8 nvariable cyw.le.mfr   \ count byte, company id (2), data
# ================================================================================
NVARIABLE "cyw.le.mfr", CYWDOTLEDOTMFR, 8
END CYWDOTLEDOTMFR
# ================================================================================
# #12 nvariable cyw.le.pkt   \ opcode, length, 32 parameter bytes
# ================================================================================
NVARIABLE "cyw.le.pkt", CYWDOTLEDOTPKT, 12
END CYWDOTLEDOTPKT
# ================================================================================
# variable cyw.le.n
# ================================================================================
VARIABLE "cyw.le.n", CYWDOTLEDOTN
END CYWDOTLEDOTN
# ================================================================================
# : cyw.le.b, ( c -- )  cyw.le.pkt cyw.le.n @ + c!  1 cyw.le.n +! ;
# ================================================================================
COLON "cyw.le.b,", CYWDOTLEDOTBCOMMA /* ( c -- ) */
.word XT_CYWDOTLEDOTPKT, XT_CYWDOTLEDOTN, XT_FETCH, XT_PLUS, XT_CSTORE, XT_ONE, XT_CYWDOTLEDOTN, XT_PLUSSTORE, XT_EXIT
END CYWDOTLEDOTBCOMMA
# ================================================================================
# : cyw.le.s, ( c-addr u -- )  0 ?do  dup i + c@ cyw.le.b,  loop drop ;
# ================================================================================
COLON "cyw.le.s,", CYWDOTLEDOTSCOMMA /* ( c-addr u -- ) */
.word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: .word XT_DUP, XT_I, XT_PLUS, XT_CFETCH, XT_CYWDOTLEDOTBCOMMA, XT_DOLOOP, 2b
1: .word XT_DROP, XT_EXIT
END CYWDOTLEDOTSCOMMA
# ================================================================================
# : cyw.le.room? ( name-u mfr-u -- )  + #22 > if #-24 throw then ;
# ================================================================================
COLON "cyw.le.room?", CYWDOTLEDOTROOMQ /* ( name-u mfr-u -- ) */
.word XT_PLUS, XT_DOLITERAL, 0x16, XT_GREATER, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0xFFFFFFE8, XT_THROW
1: .word XT_EXIT
END CYWDOTLEDOTROOMQ
# ================================================================================
# : cyw.le.name! ( c-addr u -- )   \ the advertised name
# ================================================================================
COLON "cyw.le.name!", CYWDOTLEDOTNAMEBANG /* ( c-addr u -- ) the advertised name */
    # dup cyw.le.mfr c@ dup if 2 - then cyw.le.room?
    .word XT_DUP, XT_CYWDOTLEDOTMFR, XT_CFETCH, XT_DUP, XT_DOCONDBRANCH, 1f, XT_TWO, XT_MINUS
1:  .word XT_CYWDOTLEDOTROOMQ
    # dup cyw.le.name c!  cyw.le.name 1+ swap move ;
    .word XT_DUP, XT_CYWDOTLEDOTNAME, XT_CSTORE, XT_CYWDOTLEDOTNAME, XT_1PLUS, XT_SWAP, XT_MOVE, XT_EXIT
END CYWDOTLEDOTNAMEBANG
# ================================================================================
# : cyw.le.mfr! ( c-addr u id -- )   \ manufacturer data: company id, u bytes
# ================================================================================
COLON "cyw.le.mfr!", CYWDOTLEDOTMFRBANG /* ( c-addr u id -- ) manufacturer data: company id, u bytes */
    # >r  cyw.le.name c@ over cyw.le.room?
    .word XT_TO_R, XT_CYWDOTLEDOTNAME, XT_CFETCH, XT_OVER, XT_CYWDOTLEDOTROOMQ
    # dup 2 + cyw.le.mfr c!  r@ cyw.le.mfr 1+ c!  r> 8 rshift cyw.le.mfr 2 + c!
    .word XT_DUP, XT_TWO, XT_PLUS, XT_CYWDOTLEDOTMFR, XT_CSTORE, XT_R_FETCH, XT_CYWDOTLEDOTMFR, XT_1PLUS, XT_CSTORE, XT_R_FROM, XT_DOLITERAL, 0x8, XT_RSHIFT, XT_CYWDOTLEDOTMFR, XT_TWO, XT_PLUS, XT_CSTORE
    # cyw.le.mfr 3 + swap move ;
    .word XT_CYWDOTLEDOTMFR, XT_DOLITERAL, 0x3, XT_PLUS, XT_SWAP, XT_MOVE, XT_EXIT
END CYWDOTLEDOTMFRBANG
# ================================================================================
# : cyw.le.data ( -- )   \ LE Set Advertising Data into cyw.le.pkt
# ================================================================================
COLON "cyw.le.data", CYWDOTLEDOTDATA /* ( -- ) LE Set Advertising Data into cyw.le.pkt */
    # cyw.le.pkt #48 0 fill  0 cyw.le.n !
    .word XT_CYWDOTLEDOTPKT, XT_DOLITERAL, 0x30, XT_ZERO, XT_FILL, XT_ZERO, XT_CYWDOTLEDOTN, XT_STORE
    # $08 cyw.le.b,  $20 cyw.le.b,  #32 cyw.le.b,  0 cyw.le.b,   \ significant length later
    .word XT_DOLITERAL, 0x8, XT_CYWDOTLEDOTBCOMMA, XT_DOLITERAL, 0x20, XT_CYWDOTLEDOTBCOMMA, XT_DOLITERAL, 0x20, XT_CYWDOTLEDOTBCOMMA, XT_ZERO, XT_CYWDOTLEDOTBCOMMA
    # 2 cyw.le.b,  $01 cyw.le.b,  $06 cyw.le.b,   \ flags
    .word XT_TWO, XT_CYWDOTLEDOTBCOMMA, XT_DOLITERAL, 0x1, XT_CYWDOTLEDOTBCOMMA, XT_DOLITERAL, 0x6, XT_CYWDOTLEDOTBCOMMA
    # cyw.le.name c@ ?dup if
    .word XT_CYWDOTLEDOTNAME, XT_CFETCH, XT_QDUP, XT_DOCONDBRANCH, 1f
    # dup 1+ cyw.le.b,  $09 cyw.le.b,  cyw.le.name 1+ swap cyw.le.s,  then
    .word XT_DUP, XT_1PLUS, XT_CYWDOTLEDOTBCOMMA, XT_DOLITERAL, 0x9, XT_CYWDOTLEDOTBCOMMA, XT_CYWDOTLEDOTNAME, XT_1PLUS, XT_SWAP, XT_CYWDOTLEDOTSCOMMA
1:
    # cyw.le.mfr c@ ?dup if
    .word XT_CYWDOTLEDOTMFR, XT_CFETCH, XT_QDUP, XT_DOCONDBRANCH, 2f
    # dup 1+ cyw.le.b,  $FF cyw.le.b,  cyw.le.mfr 1+ swap cyw.le.s,  then
    .word XT_DUP, XT_1PLUS, XT_CYWDOTLEDOTBCOMMA, XT_DOLITERAL, 0xFF, XT_CYWDOTLEDOTBCOMMA, XT_CYWDOTLEDOTMFR, XT_1PLUS, XT_SWAP, XT_CYWDOTLEDOTSCOMMA
2:
    # cyw.le.n @ 4 - cyw.le.pkt 3 + c! ;
    .word XT_CYWDOTLEDOTN, XT_FETCH, XT_FOUR, XT_MINUS, XT_CYWDOTLEDOTPKT, XT_DOLITERAL, 0x3, XT_PLUS, XT_CSTORE, XT_EXIT
END CYWDOTLEDOTDATA
# ================================================================================
# : (cyw.le.update) ( -- f )
# ================================================================================
COLON "(cyw.le.update)", LPARENCYWDOTLEDOTUPDATERPAREN /* ( -- f ) */
    # cyw.le.data  cyw.le.pkt #35 1 cyw.bt.send 0= if false exit then
    .word XT_CYWDOTLEDOTDATA, XT_CYWDOTLEDOTPKT, XT_DOLITERAL, 0x23, XT_ONE, XT_CYWDOTBTDOTSEND, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FALSE, XT_FINISH
1:
    # #500 0 do
    .word XT_DOLITERAL, 0x1F4, XT_ZERO, XT_DODO
2:
    # cyw.bt.recv if
    .word XT_CYWDOTBTDOTRECV, XT_DOCONDBRANCH, 3f
      # cyw.bt.rxtype @ 4 =  cyw.bt.rx c@ $0E = and if
      .word XT_CYWDOTBTDOTRXTYPE, XT_FETCH, XT_FOUR, XT_EQUAL, XT_CYWDOTBTDOTRX, XT_CFETCH, XT_DOLITERAL, 0xE, XT_EQUAL, XT_AND, XT_DOCONDBRANCH, 3f
        # cyw.hci.status 0= unloop exit then
        .word XT_CYWDOTHCIDOTSTATUS, XT_ZEROEQUAL, XT_UNLOOP, XT_FINISH
3:
    # then  1 ms
    .word XT_ONE, XT_MS
    # loop  false ;
    .word XT_DOLOOP, 2b, XT_FALSE, XT_EXIT
END LPARENCYWDOTLEDOTUPDATERPAREN
# ================================================================================
# : cyw.le.update ( -- f )   \ send the name and data now; true when accepted
# ================================================================================
COLON "cyw.le.update", CYWDOTLEDOTUPDATE /* ( -- f ) send the name and data now; true when accepted */
    # ['] (cyw.le.update) cyw.locked ;
    .word XT_DOXLITERAL, XT_LPARENCYWDOTLEDOTUPDATERPAREN, XT_CYWDOTLOCKED, XT_EXIT
END CYWDOTLEDOTUPDATE

# --- cyw.wifi: Wi-Fi control channel (SDPCM frames over F2) ---------------
# Every F2 frame starts with a 12-byte SDPCM header: len, ~len (16 bit),
# sequence, channel (low 4 bits: 0 control, 1 event, 2 data), next length,
# header length (offset of the payload), flow control, credit (the highest
# sequence number the chip will take), 2 reserved. Event payloads are
# big-endian. Messages are printed by the operator task only (led-task is
# silent).

# ======================================================================================
# : cyw.wifi.h@ ( addr -- u )  dup c@ swap 1+ c@ 8 lshift or ;   \ 16 bit, little-endian
# ======================================================================================
COLON "cyw.wifi.h@", CYWDOTWIFIDOTHAT /* ( addr -- u ) */
.word XT_DUP, XT_CFETCH, XT_SWAP, XT_1PLUS, XT_CFETCH, XT_DOLITERAL, 0x8, XT_LSHIFT, XT_OR, XT_EXIT
END CYWDOTWIFIDOTHAT
# ====================================================================================
# : cyw.wifi.bh@ ( addr -- u )  dup c@ 8 lshift swap 1+ c@ or ;   \ 16 bit, big-endian
# ====================================================================================
COLON "cyw.wifi.bh@", CYWDOTWIFIDOTBHAT /* ( addr -- u ) */
.word XT_DUP, XT_CFETCH, XT_DOLITERAL, 0x8, XT_LSHIFT, XT_SWAP, XT_1PLUS, XT_CFETCH, XT_OR, XT_EXIT
END CYWDOTWIFIDOTBHAT
# ===================================================================================
# : cyw.wifi.b@ ( addr -- u )  dup cyw.wifi.bh@ #16 lshift swap 2 + cyw.wifi.bh@ or ;
# ===================================================================================
COLON "cyw.wifi.b@", CYWDOTWIFIDOTBAT /* ( addr -- u ) */
.word XT_DUP, XT_CYWDOTWIFIDOTBHAT, XT_DOLITERAL, 0x10, XT_LSHIFT, XT_SWAP, XT_TWO, XT_PLUS, XT_CYWDOTWIFIDOTBHAT, XT_OR, XT_EXIT
END CYWDOTWIFIDOTBAT

# ================================================================================
# #2048 constant cyw.wifi.max
# ================================================================================
CONSTANT "cyw.wifi.max", CYWDOTWIFIDOTMAX, 0x800
END CYWDOTWIFIDOTMAX
# ================================================================================
# cyw.wifi.max cell / nvariable cyw.wifi.rx   \ received frame
# ================================================================================
NVARIABLE "cyw.wifi.rx", CYWDOTWIFIDOTRX, 512
END CYWDOTWIFIDOTRX
# ================================================================================
# variable cyw.wifi.rx#   \ its length
# ================================================================================
VARIABLE "cyw.wifi.rx#", CYWDOTWIFIDOTRXHASH
END CYWDOTWIFIDOTRXHASH

# ================================================================================
# : cyw.wifi.pending ( -- len )   \ length of the F2 frame waiting, 0 if none
# ================================================================================
COLON "cyw.wifi.pending", CYWDOTWIFIDOTPENDING /* ( -- len ) length of the F2 frame waiting, 0 if none */
    # cyw.spi.f-bus cyw.spi.bus-status 4 cyw.spi@
    .word XT_CYWDOTSPIDOTFMINUSBUS, XT_CYWDOTSPIDOTBUSMINUSSTATUS, XT_FOUR, XT_CYWDOTSPIAT
    # dup $100 and if $FFE00 and 9 rshift else drop 0 then ;
    .word XT_DUP, XT_DOLITERAL, 0x100, XT_AND, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0xFFE00, XT_AND, XT_DOLITERAL, 0x9, XT_RSHIFT, XT_DOBRANCH, 2f
1:  .word XT_DROP, XT_ZERO
2:  .word XT_EXIT
END CYWDOTWIFIDOTPENDING
# ================================================================================
# : cyw.wifi.wait ( ms -- len )   \ wait up to ms for a frame
# ================================================================================
COLON "cyw.wifi.wait", CYWDOTWIFIDOTWAIT /* ( ms -- len ) wait up to ms for a frame */
    # 0 ?do  cyw.wifi.pending ?dup if unloop exit then  1 ms  loop  0 ;
    .word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_CYWDOTWIFIDOTPENDING, XT_QDUP, XT_DOCONDBRANCH, 3f, XT_UNLOOP, XT_FINISH
3:  .word XT_ONE, XT_MS, XT_DOLOOP, 2b
1:  .word XT_ZERO, XT_EXIT
END CYWDOTWIFIDOTWAIT
# ====================================================================================
# : cyw.wifi.read ( len -- )   \ read the waiting frame (len 1..2047) into cyw.wifi.rx
# ====================================================================================
COLON "cyw.wifi.read", CYWDOTWIFIDOTREAD /* ( len -- ) read the waiting frame (len 1..2047) into cyw.wifi.rx */
    # dup cyw.wifi.rx# !  >r false cyw.spi.f-wlan 0 r@ cyw.spi.cmd
    .word XT_DUP, XT_CYWDOTWIFIDOTRXHASH, XT_STORE, XT_TO_R, XT_FALSE, XT_CYWDOTSPIDOTFMINUSWLAN, XT_ZERO, XT_R_FETCH, XT_CYWDOTSPIDOTCMD
    # cyw.wifi.rx r> 3 + 2 rshift cyw.spi.rx cyw.spi.status ! ;
    .word XT_CYWDOTWIFIDOTRX, XT_R_FROM, XT_DOLITERAL, 0x3, XT_PLUS, XT_TWO, XT_RSHIFT, XT_CYW_SPI_RX, XT_CYWDOTSPIDOTSTATUS, XT_STORE, XT_EXIT
END CYWDOTWIFIDOTREAD

# ================================================================================
# : cyw.wifi.chan ( -- n )  cyw.wifi.rx 5 + c@ $f and ;
# ================================================================================
COLON "cyw.wifi.chan", CYWDOTWIFIDOTCHAN /* ( -- n ) */
.word XT_CYWDOTWIFIDOTRX, XT_DOLITERAL, 0x5, XT_PLUS, XT_CFETCH, XT_DOLITERAL, 0xF, XT_AND, XT_EXIT
END CYWDOTWIFIDOTCHAN
# ================================================================================
# : cyw.wifi.hdr ( -- n )  cyw.wifi.rx 7 + c@ ;
# ================================================================================
COLON "cyw.wifi.hdr", CYWDOTWIFIDOTHDR /* ( -- n ) */
.word XT_CYWDOTWIFIDOTRX, XT_DOLITERAL, 0x7, XT_PLUS, XT_CFETCH, XT_EXIT
END CYWDOTWIFIDOTHDR
# ==================================================================================
# : cyw.wifi.valid? ( -- f )   \ len and ~len agree, len = frame, header length sane
# ==================================================================================
COLON "cyw.wifi.valid?", CYWDOTWIFIDOTVALIDQ /* ( -- f ) len and ~len agree, len = frame, header length sane */
    # cyw.wifi.rx cyw.wifi.h@  dup cyw.wifi.rx 2 + cyw.wifi.h@ xor $ffff =
    .word XT_CYWDOTWIFIDOTRX, XT_CYWDOTWIFIDOTHAT, XT_DUP, XT_CYWDOTWIFIDOTRX, XT_TWO, XT_PLUS, XT_CYWDOTWIFIDOTHAT, XT_XOR, XT_DOLITERAL, 0xFFFF, XT_EQUAL
    # swap cyw.wifi.rx# @ = and
    .word XT_SWAP, XT_CYWDOTWIFIDOTRXHASH, XT_FETCH, XT_EQUAL, XT_AND
    # cyw.wifi.hdr dup #12 < 0= swap cyw.wifi.rx# @ > 0= and and ;
    .word XT_CYWDOTWIFIDOTHDR, XT_DUP, XT_DOLITERAL, 0xC, XT_LESS, XT_ZEROEQUAL, XT_SWAP, XT_CYWDOTWIFIDOTRXHASH, XT_FETCH, XT_GREATER, XT_ZEROEQUAL, XT_AND, XT_AND, XT_EXIT
END CYWDOTWIFIDOTVALIDQ
# ====================================================================================
# : cyw.wifi.credit! ( -- )   \ take the credit from a received header (channels 0..2)
# ====================================================================================
COLON "cyw.wifi.credit!", CYWDOTWIFIDOTCREDITBANG /* ( -- ) take the credit from a received header (channels 0..2) */
    # cyw.wifi.chan 3 < if
    .word XT_CYWDOTWIFIDOTCHAN, XT_DOLITERAL, 0x3, XT_LESS, XT_DOCONDBRANCH, 1f
    # cyw.wifi.rx 9 + c@  dup cyw.wifi.seq @ - $ff and $40 > if
    .word XT_CYWDOTWIFIDOTRX, XT_DOLITERAL, 0x9, XT_PLUS, XT_CFETCH, XT_DUP, XT_CYWDOTWIFIDOTSEQ, XT_FETCH, XT_MINUS, XT_DOLITERAL, 0xFF, XT_AND, XT_DOLITERAL, 0x40, XT_GREATER, XT_DOCONDBRANCH, 2f
      # drop cyw.wifi.seq @ 2 + $ff and  then
      .word XT_DROP, XT_CYWDOTWIFIDOTSEQ, XT_FETCH, XT_TWO, XT_PLUS, XT_DOLITERAL, 0xFF, XT_AND
2:
    # cyw.wifi.credit !  then ;
    .word XT_CYWDOTWIFIDOTCREDIT, XT_STORE
1:  .word XT_EXIT
END CYWDOTWIFIDOTCREDITBANG
# ======================================================================================
# : cyw.wifi.recv ( -- f )   \ read the waiting frame, if any; check it, take its credit
# ======================================================================================
COLON "cyw.wifi.recv", CYWDOTWIFIDOTRECV /* ( -- f ) read the waiting frame, if any; check it, take its credit */
    # cyw.wifi.pending ?dup 0= if false exit then
    .word XT_CYWDOTWIFIDOTPENDING, XT_QDUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FALSE, XT_FINISH
1:
    # cyw.wifi.read  cyw.wifi.valid? dup if cyw.wifi.credit! then ;
    .word XT_CYWDOTWIFIDOTREAD, XT_CYWDOTWIFIDOTVALIDQ, XT_DUP, XT_DOCONDBRANCH, 2f, XT_CYWDOTWIFIDOTCREDITBANG
2:  .word XT_EXIT
END CYWDOTWIFIDOTRECV

# ================================================================================
# : cyw.wifi.payload ( -- addr )  cyw.wifi.rx cyw.wifi.hdr + ;
# ================================================================================
COLON "cyw.wifi.payload", CYWDOTWIFIDOTPAYLOAD /* ( -- addr ) */
.word XT_CYWDOTWIFIDOTRX, XT_CYWDOTWIFIDOTHDR, XT_PLUS, XT_EXIT
END CYWDOTWIFIDOTPAYLOAD
# ======================================================================================
# : cyw.wifi.event ( -- addr )   \ event frame: after the 4-byte BDC header + its offset
# ======================================================================================
COLON "cyw.wifi.event", CYWDOTWIFIDOTEVENT /* ( -- addr ) event frame: after the 4-byte BDC header + its offset */
    # cyw.wifi.payload dup 3 + c@ 4 * + 4 + ;
    .word XT_CYWDOTWIFIDOTPAYLOAD, XT_DUP, XT_DOLITERAL, 0x3, XT_PLUS, XT_CFETCH, XT_FOUR, XT_STAR, XT_PLUS, XT_FOUR, XT_PLUS, XT_EXIT
END CYWDOTWIFIDOTEVENT
# ================================================================================
# : cyw.wifi.dump ( addr n -- )   \ hex, 16 bytes a line
# ================================================================================
COLON "cyw.wifi.dump", CYWDOTWIFIDOTDUMP /* ( addr n -- ) hex, 16 bytes a line */
    # base @ >r hex
    .word XT_BASE, XT_FETCH, XT_TO_R, XT_HEX
    # 0 ?do  dup i + c@ cyw.hci.c.  i #15 and #15 = if cr then  loop drop
    .word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_DUP, XT_I, XT_PLUS, XT_CFETCH, XT_CYWDOTHCIDOTCDOT, XT_I, XT_DOLITERAL, 0xF, XT_AND, XT_DOLITERAL, 0xF, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_CR
3:  .word XT_DOLOOP, 2b
1:  .word XT_DROP
    # r> base ! cr ;
    .word XT_R_FROM, XT_BASE, XT_STORE, XT_CR, XT_EXIT
END CYWDOTWIFIDOTDUMP
# ================================================================================
# : cyw.wifi.. ( -- )   \ print the received frame's header (and event type)
# ================================================================================
COLON "cyw.wifi..", CYWDOTWIFIDOTDOT /* ( -- ) print the received frame's header (and event type) */
    # base @ >r decimal
    .word XT_BASE, XT_FETCH, XT_TO_R, XT_DECIMAL
    # ." len " cyw.wifi.rx cyw.wifi.h@ .  ." seq " cyw.wifi.rx 4 + c@ .
    STRING "len "
    .word XT_TYPE, XT_CYWDOTWIFIDOTRX, XT_CYWDOTWIFIDOTHAT, XT_DOT
    STRING "seq "
    .word XT_TYPE, XT_CYWDOTWIFIDOTRX, XT_FOUR, XT_PLUS, XT_CFETCH, XT_DOT
    # ." chan " cyw.wifi.chan .  ." hdr " cyw.wifi.hdr .  ." credit " cyw.wifi.rx 9 + c@ .
    STRING "chan "
    .word XT_TYPE, XT_CYWDOTWIFIDOTCHAN, XT_DOT
    STRING "hdr "
    .word XT_TYPE, XT_CYWDOTWIFIDOTHDR, XT_DOT
    STRING "credit "
    .word XT_TYPE, XT_CYWDOTWIFIDOTRX, XT_DOLITERAL, 0x9, XT_PLUS, XT_CFETCH, XT_DOT
    # cyw.wifi.chan 1 = if
    .word XT_CYWDOTWIFIDOTCHAN, XT_ONE, XT_EQUAL, XT_DOCONDBRANCH, 1f
    # cyw.wifi.event  dup #12 + cyw.wifi.bh@ $886C = if
    .word XT_CYWDOTWIFIDOTEVENT, XT_DUP, XT_DOLITERAL, 0xC, XT_PLUS, XT_CYWDOTWIFIDOTBHAT, XT_DOLITERAL, 0x886C, XT_EQUAL, XT_DOCONDBRANCH, 2f
      # ." event " dup #28 + cyw.wifi.b@ .  ." status " dup #32 + cyw.wifi.b@ .
      STRING "event "
      .word XT_TYPE, XT_DUP, XT_DOLITERAL, 0x1C, XT_PLUS, XT_CYWDOTWIFIDOTBAT, XT_DOT
      STRING "status "
      .word XT_TYPE, XT_DUP, XT_DOLITERAL, 0x20, XT_PLUS, XT_CYWDOTWIFIDOTBAT, XT_DOT
      # ." reason " #36 + cyw.wifi.b@ .
      STRING "reason "
      .word XT_TYPE, XT_DOLITERAL, 0x24, XT_PLUS, XT_CYWDOTWIFIDOTBAT, XT_DOT
    # else drop ." (not an event)" then
    .word XT_DOBRANCH, 1f
2:  .word XT_DROP
    STRING "(not an event)"
    .word XT_TYPE
1:
    # then  r> base ! cr ;
    .word XT_R_FROM, XT_BASE, XT_STORE, XT_CR, XT_EXIT
END CYWDOTWIFIDOTDOT

# ================================================================================
# 0 constant cyw.wifi.get   \ CDC kind
# ================================================================================
CONSTANT "cyw.wifi.get", CYWDOTWIFIDOTGET, 0x0
/*
   Sending: an ioctl is one frame on the control channel: SDPCM header
   (len unpadded, hdr 12), CDC header (cmd, data len, flags = kind,
   id, status), data; written to F2 padded to 4 bytes. The reply carries
   the same id; its CDC status 0 = done, the data follows the CDC header.
*/
END CYWDOTWIFIDOTGET
# ================================================================================
# 2 constant cyw.wifi.set
# ================================================================================
CONSTANT "cyw.wifi.set", CYWDOTWIFIDOTSET, 0x2
END CYWDOTWIFIDOTSET
# ================================================================================
# #262 constant cyw.wifi.getvar
# ================================================================================
CONSTANT "cyw.wifi.getvar", CYWDOTWIFIDOTGETVAR, 0x106
END CYWDOTWIFIDOTGETVAR
# ================================================================================
# #263 constant cyw.wifi.setvar
# ================================================================================
CONSTANT "cyw.wifi.setvar", CYWDOTWIFIDOTSETVAR, 0x107
END CYWDOTWIFIDOTSETVAR

# ================================================================================
# cyw.wifi.max cell+ cell / nvariable cyw.wifi.tx   \ command word, frame
# ================================================================================
NVARIABLE "cyw.wifi.tx", CYWDOTWIFIDOTTX, 513
END CYWDOTWIFIDOTTX
# ================================================================================
# : cyw.wifi.frame ( -- addr )  cyw.wifi.tx cell+ ;
# ================================================================================
COLON "cyw.wifi.frame", CYWDOTWIFIDOTFRAME /* ( -- addr ) */
.word XT_CYWDOTWIFIDOTTX, XT_CELLPLUS, XT_EXIT
END CYWDOTWIFIDOTFRAME
# ================================================================================
# : cyw.wifi.c! ( c off -- )  cyw.wifi.frame + c! ;
# ================================================================================
COLON "cyw.wifi.c!", CYWDOTWIFIDOTCBANG /* ( c off -- ) */
.word XT_CYWDOTWIFIDOTFRAME, XT_PLUS, XT_CSTORE, XT_EXIT
END CYWDOTWIFIDOTCBANG
# =================================================================================
# : cyw.wifi.h! ( u off -- )  2dup cyw.wifi.c!  swap 8 rshift swap 1+ cyw.wifi.c! ;
# =================================================================================
COLON "cyw.wifi.h!", CYWDOTWIFIDOTHBANG /* ( u off -- ) */
.word XT_2DUP, XT_CYWDOTWIFIDOTCBANG, XT_SWAP, XT_DOLITERAL, 0x8, XT_RSHIFT, XT_SWAP, XT_1PLUS, XT_CYWDOTWIFIDOTCBANG, XT_EXIT
END CYWDOTWIFIDOTHBANG
# ====================================================================================
# : cyw.wifi.w! ( u off -- )  2dup cyw.wifi.h!  swap #16 rshift swap 2 + cyw.wifi.h! ;
# ====================================================================================
COLON "cyw.wifi.w!", CYWDOTWIFIDOTWBANG /* ( u off -- ) */
.word XT_2DUP, XT_CYWDOTWIFIDOTHBANG, XT_SWAP, XT_DOLITERAL, 0x10, XT_RSHIFT, XT_SWAP, XT_TWO, XT_PLUS, XT_CYWDOTWIFIDOTHBANG, XT_EXIT
END CYWDOTWIFIDOTWBANG
# ================================================================================
# variable cyw.wifi.id   \ id of the last ioctl
# ================================================================================
VARIABLE "cyw.wifi.id", CYWDOTWIFIDOTID
END CYWDOTWIFIDOTID
# ================================================================================
# variable cyw.wifi.trace   \ true: print frames skipped while waiting for a reply
# ================================================================================
VARIABLE "cyw.wifi.trace", CYWDOTWIFIDOTTRACE
END CYWDOTWIFIDOTTRACE
# ================================================================================
# variable cyw.wifi.hook   \ xt run on each received frame that is not the reply
# ================================================================================
VARIABLE "cyw.wifi.hook", CYWDOTWIFIDOTHOOK
END CYWDOTWIFIDOTHOOK
# (0 = none): any task, cyw.lock held: no output, no chip words

# ================================================================================
# : cyw.wifi.credit? ( -- f )   \ may we send a frame?
# ================================================================================
COLON "cyw.wifi.credit?", CYWDOTWIFIDOTCREDITQ /* ( -- f ) may we send a frame? */
    # cyw.wifi.credit @ cyw.wifi.seq @ -  dup $ff and 0<>  swap $80 and 0= and ;
    .word XT_CYWDOTWIFIDOTCREDIT, XT_FETCH, XT_CYWDOTWIFIDOTSEQ, XT_FETCH, XT_MINUS, XT_DUP, XT_DOLITERAL, 0xFF, XT_AND, XT_NOTZEROEQUAL, XT_SWAP, XT_DOLITERAL, 0x80, XT_AND, XT_ZEROEQUAL, XT_AND, XT_EXIT
END CYWDOTWIFIDOTCREDITQ
# =================================================================================
# : cyw.wifi.get-credit ( -- f )   \ read frames for up to 100 ms until we may send
# =================================================================================
COLON "cyw.wifi.get-credit", CYWDOTWIFIDOTGETMINUSCREDIT /* ( -- f ) read frames for up to 100 ms until we may send */
    # #100 0 do  cyw.wifi.credit? if unloop true exit then
    .word XT_DOLITERAL, 0x64, XT_ZERO, XT_DODO
1:  .word XT_CYWDOTWIFIDOTCREDITQ, XT_DOCONDBRANCH, 2f, XT_UNLOOP, XT_TRUE, XT_FINISH
2:
    # cyw.wifi.recv drop  1 ms  loop  cyw.wifi.credit? ;
    .word XT_CYWDOTWIFIDOTRECV, XT_DROP, XT_ONE, XT_MS, XT_DOLOOP, 1b, XT_CYWDOTWIFIDOTCREDITQ, XT_EXIT
END CYWDOTWIFIDOTGETMINUSCREDIT
# ================================================================================
# : cyw.wifi.cdc ( -- addr )  cyw.wifi.payload ;   \ of a received control frame
# ================================================================================
COLON "cyw.wifi.cdc", CYWDOTWIFIDOTCDC /* ( -- addr ) */
.word XT_CYWDOTWIFIDOTPAYLOAD, XT_EXIT
END CYWDOTWIFIDOTCDC
# ================================================================================
# : cyw.wifi.reply ( -- addr )  cyw.wifi.cdc #16 + ;   \ its data
# ================================================================================
COLON "cyw.wifi.reply", CYWDOTWIFIDOTREPLY /* ( -- addr ) */
.word XT_CYWDOTWIFIDOTCDC, XT_DOLITERAL, 0x10, XT_PLUS, XT_EXIT
END CYWDOTWIFIDOTREPLY
# ================================================================================
# : cyw.wifi.status ( -- u )   \ CDC status of the reply, 0 = done
# ================================================================================
COLON "cyw.wifi.status", CYWDOTWIFIDOTSTATUS /* ( -- u ) CDC status of the reply, 0 = done */
    # cyw.wifi.cdc #12 + dup cyw.wifi.h@ swap 2 + cyw.wifi.h@ #16 lshift or ;
    .word XT_CYWDOTWIFIDOTCDC, XT_DOLITERAL, 0xC, XT_PLUS, XT_DUP, XT_CYWDOTWIFIDOTHAT, XT_SWAP, XT_TWO, XT_PLUS, XT_CYWDOTWIFIDOTHAT, XT_DOLITERAL, 0x10, XT_LSHIFT, XT_OR, XT_EXIT
END CYWDOTWIFIDOTSTATUS

# =================================================================================
# : cyw.wifi.send ( data len cmd kind -- f )   \ build the ioctl frame and write it
# =================================================================================
COLON "cyw.wifi.send", CYWDOTWIFIDOTSEND /* ( data len cmd kind -- f ) build the ioctl frame and write it */
    # cyw.wifi.get-credit 0= if
    .word XT_CYWDOTWIFIDOTGETMINUSCREDIT, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f
    # 2drop 2drop  operator? if ." cyw.wifi: no credit" cr then  false exit  then
    .word XT_2DROP, XT_2DROP, XT_OPERATORQ, XT_DOCONDBRANCH, 2f
    STRING "cyw.wifi: no credit"
    .word XT_TYPE, XT_CR
2:  .word XT_FALSE, XT_FINISH
1:
    # 2swap  dup #28 + >r                       ( cmd kind data len  r: total )
    .word XT_2SWAP, XT_DUP, XT_DOLITERAL, 0x1C, XT_PLUS, XT_TO_R
    # cyw.wifi.frame r@ 3 + -4 and 0 fill
    .word XT_CYWDOTWIFIDOTFRAME, XT_R_FETCH, XT_DOLITERAL, 0x3, XT_PLUS, XT_DOLITERAL, 0xFFFFFFFC, XT_AND, XT_ZERO, XT_FILL
    # r@ 0 cyw.wifi.h!  r@ invert $ffff and 2 cyw.wifi.h!
    .word XT_R_FETCH, XT_ZERO, XT_CYWDOTWIFIDOTHBANG, XT_R_FETCH, XT_INVERT, XT_DOLITERAL, 0xFFFF, XT_AND, XT_TWO, XT_CYWDOTWIFIDOTHBANG
    # cyw.wifi.seq @ 4 cyw.wifi.c!  #12 7 cyw.wifi.c!   \ channel 0, header 12
    .word XT_CYWDOTWIFIDOTSEQ, XT_FETCH, XT_FOUR, XT_CYWDOTWIFIDOTCBANG, XT_DOLITERAL, 0xC, XT_DOLITERAL, 0x7, XT_CYWDOTWIFIDOTCBANG
    # dup #16 cyw.wifi.w!  cyw.wifi.frame #28 + swap move  ( cmd kind )
    .word XT_DUP, XT_DOLITERAL, 0x10, XT_CYWDOTWIFIDOTWBANG, XT_CYWDOTWIFIDOTFRAME, XT_DOLITERAL, 0x1C, XT_PLUS, XT_SWAP, XT_MOVE
    # #20 cyw.wifi.h!  #12 cyw.wifi.w!
    .word XT_DOLITERAL, 0x14, XT_CYWDOTWIFIDOTHBANG, XT_DOLITERAL, 0xC, XT_CYWDOTWIFIDOTWBANG
    # cyw.wifi.id @ 1+ $ffff and dup cyw.wifi.id !  #22 cyw.wifi.h!
    .word XT_CYWDOTWIFIDOTID, XT_FETCH, XT_1PLUS, XT_DOLITERAL, 0xFFFF, XT_AND, XT_DUP, XT_CYWDOTWIFIDOTID, XT_STORE, XT_DOLITERAL, 0x16, XT_CYWDOTWIFIDOTHBANG
    # cyw.wifi.seq @ 1+ $ff and cyw.wifi.seq !
    .word XT_CYWDOTWIFIDOTSEQ, XT_FETCH, XT_1PLUS, XT_DOLITERAL, 0xFF, XT_AND, XT_CYWDOTWIFIDOTSEQ, XT_STORE
    # r> 3 + -4 and  >r true cyw.spi.f-wlan 0 r@ cyw.spi.cmd cyw.wifi.tx !
    .word XT_R_FROM, XT_DOLITERAL, 0x3, XT_PLUS, XT_DOLITERAL, 0xFFFFFFFC, XT_AND, XT_TO_R, XT_TRUE, XT_CYWDOTSPIDOTFMINUSWLAN, XT_ZERO, XT_R_FETCH, XT_CYWDOTSPIDOTCMD, XT_CYWDOTWIFIDOTTX, XT_STORE
    # cyw.wifi.tx r> 2 rshift 1+ cyw.spi.tx cyw.spi.status !  true ;
    .word XT_CYWDOTWIFIDOTTX, XT_R_FROM, XT_TWO, XT_RSHIFT, XT_1PLUS, XT_CYW_SPI_TX, XT_CYWDOTSPIDOTSTATUS, XT_STORE, XT_TRUE, XT_EXIT
END CYWDOTWIFIDOTSEND

# ================================================================================
# : cyw.wifi.mine? ( -- f )   \ received frame is the reply to the last ioctl?
# ================================================================================
COLON "cyw.wifi.mine?", CYWDOTWIFIDOTMINEQ /* ( -- f ) received frame is the reply to the last ioctl? */
    # cyw.wifi.chan 0=  cyw.wifi.cdc #10 + cyw.wifi.h@ cyw.wifi.id @ = and ;
    .word XT_CYWDOTWIFIDOTCHAN, XT_ZEROEQUAL, XT_CYWDOTWIFIDOTCDC, XT_DOLITERAL, 0xA, XT_PLUS, XT_CYWDOTWIFIDOTHAT, XT_CYWDOTWIFIDOTID, XT_FETCH, XT_EQUAL, XT_AND, XT_EXIT
END CYWDOTWIFIDOTMINEQ
# ================================================================================
# : cyw.wifi.answer ( ms -- f )   \ wait for the reply; true if its status is 0
# ================================================================================
COLON "cyw.wifi.answer", CYWDOTWIFIDOTANSWER /* ( ms -- f ) wait for the reply; true if its status is 0 */
    # 0 ?do
    .word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
    # cyw.wifi.pending ?dup if
    .word XT_CYWDOTWIFIDOTPENDING, XT_QDUP, XT_DOCONDBRANCH, 3f
      # cyw.wifi.read  cyw.wifi.valid? if
      .word XT_CYWDOTWIFIDOTREAD, XT_CYWDOTWIFIDOTVALIDQ, XT_DOCONDBRANCH, 4f
        # cyw.wifi.credit!
        .word XT_CYWDOTWIFIDOTCREDITBANG
        # cyw.wifi.mine? if
        .word XT_CYWDOTWIFIDOTMINEQ, XT_DOCONDBRANCH, 5f
          # unloop cyw.wifi.status
          .word XT_UNLOOP, XT_CYWDOTWIFIDOTSTATUS
          # dup operator? and if ." ioctl status " dup . cr then  0= exit
          .word XT_DUP, XT_OPERATORQ, XT_AND, XT_DOCONDBRANCH, 6f
          STRING "ioctl status "
          .word XT_TYPE, XT_DUP, XT_DOT, XT_CR
6:        .word XT_ZEROEQUAL, XT_FINISH
        # then
5:      # cyw.wifi.hook @ ?dup if execute then
        .word XT_CYWDOTWIFIDOTHOOK, XT_FETCH, XT_QDUP, XT_DOCONDBRANCH, 7f, XT_EXECUTE
7:
        # cyw.wifi.trace @ operator? and if ." skipped: " cyw.wifi.. then
        .word XT_CYWDOTWIFIDOTTRACE, XT_FETCH, XT_OPERATORQ, XT_AND, XT_DOCONDBRANCH, 8f
        STRING "skipped: "
        .word XT_TYPE, XT_CYWDOTWIFIDOTDOT
8:
      # else operator? if ." cyw.wifi: bad SDPCM header" cr then then
      .word XT_DOBRANCH, 9f
4:    .word XT_OPERATORQ, XT_DOCONDBRANCH, 9f
      STRING "cyw.wifi: bad SDPCM header"
      .word XT_TYPE, XT_CR
9:
    # else 1 ms then
    .word XT_DOBRANCH, 10f
3:  .word XT_ONE, XT_MS
10:
    # loop  operator? if ." cyw.wifi: no reply" cr then  false ;
    .word XT_DOLOOP, 2b
1:  .word XT_OPERATORQ, XT_DOCONDBRANCH, 11f
    STRING "cyw.wifi: no reply"
    .word XT_TYPE, XT_CR
11: .word XT_FALSE, XT_EXIT
END CYWDOTWIFIDOTANSWER
# ================================================================================
# : (cyw.wifi.ioctl) ( data len cmd kind -- f )
# ================================================================================
COLON "(cyw.wifi.ioctl)", LPARENCYWDOTWIFIDOTIOCTLRPAREN /* ( data len cmd kind -- f ) */
    # cyw.wifi.send 0= if false exit then  #500 cyw.wifi.answer ;
    .word XT_CYWDOTWIFIDOTSEND, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FALSE, XT_FINISH
1:  .word XT_DOLITERAL, 0x1F4, XT_CYWDOTWIFIDOTANSWER, XT_EXIT
END LPARENCYWDOTWIFIDOTIOCTLRPAREN
# =====================================================================================
# : cyw.wifi.ioctl ( data len cmd kind -- f )   \ send, wait up to 500 ms for the reply
# =====================================================================================
COLON "cyw.wifi.ioctl", CYWDOTWIFIDOTIOCTL /* ( data len cmd kind -- f ) send, wait up to 500 ms for the reply */
    # ['] (cyw.wifi.ioctl) cyw.locked ;
    .word XT_DOXLITERAL, XT_LPARENCYWDOTWIFIDOTIOCTLRPAREN, XT_CYWDOTLOCKED, XT_EXIT
END CYWDOTWIFIDOTIOCTL

# ================================================================================
# #64 nvariable cyw.wifi.vbuf
# ================================================================================
NVARIABLE "cyw.wifi.vbuf", CYWDOTWIFIDOTVBUF, 64
/*
   iovars: data = name, NUL, value; for a get the reply data is the value
*/
END CYWDOTWIFIDOTVBUF
# ================================================================================
# : cyw.wifi.name ( c-addr u -- n )   \ name and NUL to cyw.wifi.vbuf, n = u + 1
# ================================================================================
COLON "cyw.wifi.name", CYWDOTWIFIDOTNAME /* ( c-addr u -- n ) name and NUL to cyw.wifi.vbuf, n = u + 1 */
    # cyw.wifi.vbuf #256 0 fill  dup >r cyw.wifi.vbuf swap move  r> 1+ ;
    .word XT_CYWDOTWIFIDOTVBUF, XT_DOLITERAL, 0x100, XT_ZERO, XT_FILL, XT_DUP, XT_TO_R, XT_CYWDOTWIFIDOTVBUF, XT_SWAP, XT_MOVE, XT_R_FROM, XT_1PLUS, XT_EXIT
END CYWDOTWIFIDOTNAME
# ================================================================================
# : cyw.wifi.iovar@ ( c-addr u len -- addr f )   \ get an iovar: len bytes at addr
# ================================================================================
COLON "cyw.wifi.iovar@", CYWDOTWIFIDOTIOVARAT /* ( c-addr u len -- addr f ) get an iovar: len bytes at addr */
    # >r cyw.wifi.name r> max  cyw.wifi.vbuf swap
    .word XT_TO_R, XT_CYWDOTWIFIDOTNAME, XT_R_FROM, XT_MAX, XT_CYWDOTWIFIDOTVBUF, XT_SWAP
    # cyw.wifi.getvar cyw.wifi.get cyw.wifi.ioctl
    .word XT_CYWDOTWIFIDOTGETVAR, XT_CYWDOTWIFIDOTGET, XT_CYWDOTWIFIDOTIOCTL
    # cyw.wifi.reply swap ;
    .word XT_CYWDOTWIFIDOTREPLY, XT_SWAP, XT_EXIT
END CYWDOTWIFIDOTIOVARAT
# ====================================================================================
# : cyw.wifi.iovar! ( data len c-addr u -- f )   \ set an iovar to len bytes from data
# ====================================================================================
COLON "cyw.wifi.iovar!", CYWDOTWIFIDOTIOVARBANG /* ( data len c-addr u -- f ) set an iovar to len bytes from data */
    # cyw.wifi.name                                   ( data len n )
    .word XT_CYWDOTWIFIDOTNAME
    # 2dup + #256 > if drop 2drop ." cyw.wifi: iovar too long" cr false exit then
    .word XT_2DUP, XT_PLUS, XT_DOLITERAL, 0x100, XT_GREATER, XT_DOCONDBRANCH, 1f, XT_DROP, XT_2DROP
    STRING "cyw.wifi: iovar too long"
    .word XT_TYPE, XT_CR, XT_FALSE, XT_FINISH
1:
    # 2dup + >r  cyw.wifi.vbuf + swap move   \ value after the name
    .word XT_2DUP, XT_PLUS, XT_TO_R, XT_CYWDOTWIFIDOTVBUF, XT_PLUS, XT_SWAP, XT_MOVE
    # cyw.wifi.vbuf r> cyw.wifi.setvar cyw.wifi.set cyw.wifi.ioctl ;
    .word XT_CYWDOTWIFIDOTVBUF, XT_R_FROM, XT_CYWDOTWIFIDOTSETVAR, XT_CYWDOTWIFIDOTSET, XT_CYWDOTWIFIDOTIOCTL, XT_EXIT
END CYWDOTWIFIDOTIOVARBANG

# ================================================================================
# 2 nvariable cyw.gpio.buf   \ "gpioout": mask, value (LE words)
# ================================================================================
NVARIABLE "cyw.gpio.buf", CYWDOTGPIODOTBUF, 2
/*
   chip GPIOs (0..2); the Pico 2 W LED is on GPIO 0
*/
END CYWDOTGPIODOTBUF
# ================================================================================
# : cyw.gpio! ( f n -- f )   \ set chip GPIO n on / off
# ================================================================================
COLON "cyw.gpio!", CYWDOTGPIOBANG /* ( f n -- f ) set chip GPIO n on / off */
    # 1 swap lshift  dup cyw.gpio.buf !  and cyw.gpio.buf cell+ !
    .word XT_ONE, XT_SWAP, XT_LSHIFT, XT_DUP, XT_CYWDOTGPIODOTBUF, XT_STORE, XT_AND, XT_CYWDOTGPIODOTBUF, XT_CELLPLUS, XT_STORE
    # cyw.gpio.buf 8 s" gpioout" cyw.wifi.iovar! ;
    .word XT_CYWDOTGPIODOTBUF, XT_DOLITERAL, 0x8
    STRING "gpioout"
    .word XT_CYWDOTWIFIDOTIOVARBANG, XT_EXIT
END CYWDOTGPIOBANG
# ================================================================================
# : cyw.wifi.drain ( -- )   \ read the frames waiting (startup credit, events)
# ================================================================================
COLON "cyw.wifi.drain", CYWDOTWIFIDOTDRAIN /* ( -- ) read the frames waiting (startup credit, events) */
    # begin #50 cyw.wifi.wait while cyw.wifi.recv drop repeat ;
1:  .word XT_DOLITERAL, 0x32, XT_CYWDOTWIFIDOTWAIT, XT_DOCONDBRANCH, 2f, XT_CYWDOTWIFIDOTRECV, XT_DROP, XT_DOBRANCH, 1b
2:  .word XT_EXIT
END CYWDOTWIFIDOTDRAIN

# ================================================================================
# variable led.state
# ================================================================================
VARIABLE "led.state", LEDDOTSTATE
/*
   --- on-board LED (chip GPIO 0) -----------------------------------------
   The chip cannot report gpioout, so the state is kept here.
*/
END LEDDOTSTATE
# ================================================================================
# variable led.errors   \ gpioout ioctls that failed
# ================================================================================
VARIABLE "led.errors", LEDDOTERRORS
END LEDDOTERRORS
# ================================================================================
# : cyw.led ( f -- )  dup led.state !  0 cyw.gpio! 0= if 1 led.errors +! then ;
# ================================================================================
COLON "cyw.led", CYWDOTLED /* ( f -- ) */
.word XT_DUP, XT_LEDDOTSTATE, XT_STORE, XT_ZERO, XT_CYWDOTGPIOBANG, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_ONE, XT_LEDDOTERRORS, XT_PLUSSTORE
1: .word XT_EXIT
END CYWDOTLED
# ================================================================================
# : +led ( -- )  true cyw.led ;   \ LED on
# ================================================================================
COLON "+led", PLUSLED /* ( -- ) */
.word XT_TRUE, XT_CYWDOTLED, XT_EXIT
END PLUSLED
# ================================================================================
# : -led ( -- )  false cyw.led ;   \ LED off
# ================================================================================
COLON "-led", MINUSLED /* ( -- ) */
.word XT_FALSE, XT_CYWDOTLED, XT_EXIT
END MINUSLED
# ================================================================================
# : led? ( -- f )  led.state @ ;   \ LED on?
# ================================================================================
COLON "led?", LEDQ /* ( -- f ) */
.word XT_LEDDOTSTATE, XT_FETCH, XT_EXIT
END LEDQ
# ================================================================================
# : ^led ( -- )  led? 0= cyw.led ;   \ toggle the LED
# ================================================================================
COLON "^led", CARETLED /* ( -- ) */
.word XT_LEDQ, XT_ZEROEQUAL, XT_CYWDOTLED, XT_EXIT
END CARETLED
# ================================================================================
# : led.init ( -- )   \ start the chip if it is not running (stops BT), LED off
# ================================================================================
COLON "led.init", LEDDOTINIT /* ( -- ) start the chip if it is not running (stops BT), LED off */
    # cyw.up? 0= if cyw.up cyw.wifi.drain then  -led ;
    .word XT_CYWDOTUPQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_CYWDOTUP, XT_CYWDOTWIFIDOTDRAIN
1:  .word XT_MINUSLED, XT_EXIT
END LEDDOTINIT
# ====================================================================================
# : led.step ( f -- )  cyw.up? if cyw.led else drop then ;   \ skipped while chip down
# ====================================================================================
COLON "led.step", LEDDOTSTEP /* ( f -- ) */
.word XT_CYWDOTUPQ, XT_DOCONDBRANCH, 1f, XT_CYWDOTLED, XT_DOBRANCH, 2f
1: .word XT_DROP
2: .word XT_EXIT
END LEDDOTSTEP
# ================================================================================
# 2 constant led.task#
# ================================================================================
CONSTANT "led.task#", LEDDOTTASKHASH, 0x2
END LEDDOTTASKHASH
# ================================================================================
# : cyw.led-task ( -- )   \ task: flash the LED at 2 Hz, silent (see demo)
# ================================================================================
COLON "cyw.led-task", CYWDOTLEDMINUSTASK /* ( -- ) task: flash the LED at 2 Hz, silent (see demo) */
    # begin  true led.step #250 ms  false led.step #250 ms  again ;
1:  .word XT_TRUE, XT_LEDDOTSTEP, XT_DOLITERAL, 0xFA, XT_MS, XT_FALSE, XT_LEDDOTSTEP, XT_DOLITERAL, 0xFA, XT_MS, XT_DOBRANCH, 1b, XT_EXIT
END CYWDOTLEDMINUSTASK
# ================================================================================
# : led.on ( -- )   \ start blinking: chip up, led-task as task 2, multitasking on
# ================================================================================
COLON "led.on", LEDDOTON /* ( -- ) start blinking: chip up, led-task as task 2, multitasking on */
    # led.task# task.active? if exit then
    .word XT_LEDDOTTASKHASH, XT_TASKDOTACTIVEQ, XT_DOCONDBRANCH, 1f, XT_FINISH
1:
    # led.init  ['] cyw.led-task led.task# task!  led.task# +task  multi ;
    .word XT_LEDDOTINIT, XT_DOXLITERAL, XT_CYWDOTLEDMINUSTASK, XT_LEDDOTTASKHASH, XT_TASKBANG, XT_LEDDOTTASKHASH, XT_PLUSTASK, XT_MULTI, XT_EXIT
END LEDDOTON
# ================================================================================
# : led.off ( -- )   \ stop blinking, LED off (+led / -led switch the LED itself)
# ================================================================================
COLON "led.off", LEDDOTOFF /* ( -- ) stop blinking, LED off (+led / -led switch the LED itself) */
    # led.task# cyw.-task  -led ;
    .word XT_LEDDOTTASKHASH, XT_CYWDOTMINUSTASK, XT_MINUSLED, XT_EXIT
END LEDDOTOFF


# --- cyw.wl: Wi-Fi radio, user words (stage N) ------------------------------
# The cyw.wifi. words below return flags; these throw (core/words/throwerr.s):
# -267 firmware refused, -268 chip or radio not up, -269 country refused
# (the radio is then on XX), -270 channel not allowed in the country.
# The country starts as XX (worldwide, cautious): a fresh board fails safe.

# ================================================================================
# 2 constant cyw.wlc.up
# ================================================================================
CONSTANT "cyw.wlc.up", CYWDOTWLCDOTUP, 0x2
END CYWDOTWLCDOTUP
# ================================================================================
# 3 constant cyw.wlc.down
# ================================================================================
CONSTANT "cyw.wlc.down", CYWDOTWLCDOTDOWN, 0x3
END CYWDOTWLCDOTDOWN
# ================================================================================
# #22 constant cyw.wlc.set-auth
# ================================================================================
CONSTANT "cyw.wlc.set-auth", CYWDOTWLCDOTSETMINUSAUTH, 0x16
END CYWDOTWLCDOTSETMINUSAUTH
# ================================================================================
# #30 constant cyw.wlc.set-channel
# ================================================================================
CONSTANT "cyw.wlc.set-channel", CYWDOTWLCDOTSETMINUSCHANNEL, 0x1E
END CYWDOTWLCDOTSETMINUSCHANNEL
# ================================================================================
# #64 constant cyw.wlc.set-antdiv
# ================================================================================
CONSTANT "cyw.wlc.set-antdiv", CYWDOTWLCDOTSETMINUSANTDIV, 0x40
END CYWDOTWLCDOTSETMINUSANTDIV
# ================================================================================
# #110 constant cyw.wlc.set-gmode
# ================================================================================
CONSTANT "cyw.wlc.set-gmode", CYWDOTWLCDOTSETMINUSGMODE, 0x6E
END CYWDOTWLCDOTSETMINUSGMODE
# ================================================================================
# #118 constant cyw.wlc.set-ap
# ================================================================================
CONSTANT "cyw.wlc.set-ap", CYWDOTWLCDOTSETMINUSAP, 0x76
END CYWDOTWLCDOTSETMINUSAP
# ================================================================================
# #142 constant cyw.wlc.set-band
# ================================================================================
CONSTANT "cyw.wlc.set-band", CYWDOTWLCDOTSETMINUSBAND, 0x8E
END CYWDOTWLCDOTSETMINUSBAND
# ================================================================================
# #162 constant cyw.wlc.get-up
# ================================================================================
CONSTANT "cyw.wlc.get-up", CYWDOTWLCDOTGETMINUSUP, 0xA2
END CYWDOTWLCDOTGETMINUSUP
# ================================================================================
# #159 constant cyw.wlc.get-assoclist
# ================================================================================
CONSTANT "cyw.wlc.get-assoclist", CYWDOTWLCDOTGETMINUSASSOCLIST, 0x9F
END CYWDOTWLCDOTGETMINUSASSOCLIST
# ================================================================================
# #268 constant cyw.wlc.set-wsec-pmk
# ================================================================================
CONSTANT "cyw.wlc.set-wsec-pmk", CYWDOTWLCDOTSETMINUSWSECMINUSPMK, 0x10C
END CYWDOTWLCDOTSETMINUSWSECMINUSPMK

# ================================================================================
# : cyw.wl.ok ( f -- )  0= if #-267 throw then ;
# ================================================================================
COLON "cyw.wl.ok", CYWDOTWLDOTOK /* ( f -- ) */
.word XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0xFFFFFEF5, XT_THROW
1: .word XT_EXIT
END CYWDOTWLDOTOK
# ================================================================================
# #10 nvariable cyw.wl.buf   \ small ioctl / iovar values
# ================================================================================
NVARIABLE "cyw.wl.buf", CYWDOTWLDOTBUF, 10
END CYWDOTWLDOTBUF
# ================================================================================
# : cyw.wl.u32! ( u c-addr u -- )   \ set a u32 iovar
# ================================================================================
COLON "cyw.wl.u32!", CYWDOTWLDOTU32BANG /* ( u c-addr u -- ) set a u32 iovar */
    # rot cyw.wl.buf !  cyw.wl.buf 4 2swap cyw.wifi.iovar! cyw.wl.ok ;
    .word XT_ROT, XT_CYWDOTWLDOTBUF, XT_STORE, XT_CYWDOTWLDOTBUF, XT_FOUR, XT_2SWAP, XT_CYWDOTWIFIDOTIOVARBANG, XT_CYWDOTWLDOTOK, XT_EXIT
END CYWDOTWLDOTU32BANG
# ==================================================================================
# : cyw.wl.2u32! ( u1 u2 c-addr u -- )   \ set a two-u32 iovar (bsscfg index, value)
# ==================================================================================
COLON "cyw.wl.2u32!", CYWDOTWLDOT2U32BANG /* ( u1 u2 c-addr u -- ) set a two-u32 iovar (bsscfg index, value) */
    # 2swap cyw.wl.buf cell+ !  cyw.wl.buf !  cyw.wl.buf 8 2swap cyw.wifi.iovar! cyw.wl.ok ;
    .word XT_2SWAP, XT_CYWDOTWLDOTBUF, XT_CELLPLUS, XT_STORE, XT_CYWDOTWLDOTBUF, XT_STORE, XT_CYWDOTWLDOTBUF, XT_DOLITERAL, 0x8, XT_2SWAP, XT_CYWDOTWIFIDOTIOVARBANG, XT_CYWDOTWLDOTOK, XT_EXIT
END CYWDOTWLDOT2U32BANG
# ================================================================================
# : cyw.wl.u32@ ( c-addr u -- u )  4 cyw.wifi.iovar@ cyw.wl.ok @ ;
# ================================================================================
COLON "cyw.wl.u32@", CYWDOTWLDOTU32AT /* ( c-addr u -- u ) */
.word XT_FOUR, XT_CYWDOTWIFIDOTIOVARAT, XT_CYWDOTWLDOTOK, XT_FETCH, XT_EXIT
END CYWDOTWLDOTU32AT
# ================================================================================
# : cyw.wl.cmd! ( u cmd -- )   \ ioctl set with a u32
# ================================================================================
COLON "cyw.wl.cmd!", CYWDOTWLDOTCMDBANG /* ( u cmd -- ) ioctl set with a u32 */
    # swap cyw.wl.buf !  cyw.wl.buf 4 rot cyw.wifi.set cyw.wifi.ioctl cyw.wl.ok ;
    .word XT_SWAP, XT_CYWDOTWLDOTBUF, XT_STORE, XT_CYWDOTWLDOTBUF, XT_FOUR, XT_ROT, XT_CYWDOTWIFIDOTSET, XT_CYWDOTWIFIDOTIOCTL, XT_CYWDOTWLDOTOK, XT_EXIT
END CYWDOTWLDOTCMDBANG
# ====================================================================================
# : cyw.wl.cmd ( cmd -- )  0 0 rot cyw.wifi.set cyw.wifi.ioctl cyw.wl.ok ;   \ no data
# ====================================================================================
COLON "cyw.wl.cmd", CYWDOTWLDOTCMD /* ( cmd -- ) */
.word XT_ZERO, XT_ZERO, XT_ROT, XT_CYWDOTWIFIDOTSET, XT_CYWDOTWIFIDOTIOCTL, XT_CYWDOTWLDOTOK, XT_EXIT
END CYWDOTWLDOTCMD
# ================================================================================
# : cyw.wl.cmd@ ( cmd -- u )   \ ioctl get of a u32
# ================================================================================
COLON "cyw.wl.cmd@", CYWDOTWLDOTCMDAT /* ( cmd -- u ) ioctl get of a u32 */
    # 0 cyw.wl.buf !  cyw.wl.buf 4 rot cyw.wifi.get cyw.wifi.ioctl cyw.wl.ok  cyw.wifi.reply @ ;
    .word XT_ZERO, XT_CYWDOTWLDOTBUF, XT_STORE, XT_CYWDOTWLDOTBUF, XT_FOUR, XT_ROT, XT_CYWDOTWIFIDOTGET, XT_CYWDOTWIFIDOTIOCTL, XT_CYWDOTWLDOTOK, XT_CYWDOTWIFIDOTREPLY, XT_FETCH, XT_EXIT
END CYWDOTWLDOTCMDAT

# ================================================================================
# #228 constant cyw.wl.clm-max
# ================================================================================
CONSTANT "cyw.wl.clm-max", CYWDOTWLDOTCLMMINUSMAX, 0xE4
/*
   CLM (regulatory data) from the file system, in chunks through "clmload"
*/
END CYWDOTWLDOTCLMMINUSMAX
# ================================================================================
# cyw.wl.clm-max #12 + cell / nvariable cyw.wl.dl   \ 12-byte header, chunk
# ================================================================================
NVARIABLE "cyw.wl.dl", CYWDOTWLDOTDL, 60
END CYWDOTWLDOTDL
# ================================================================================
# : cyw.wl.clm-chunk ( src n flag -- )
# ================================================================================
COLON "cyw.wl.clm-chunk", CYWDOTWLDOTCLMMINUSCHUNK /* ( src n flag -- ) */
    # $1000 or $20000 or cyw.wl.dl !  dup cyw.wl.dl cell+ !  0 cyw.wl.dl 8 + !
    .word XT_DOLITERAL, 0x1000, XT_OR, XT_DOLITERAL, 0x20000, XT_OR, XT_CYWDOTWLDOTDL, XT_STORE, XT_DUP, XT_CYWDOTWLDOTDL, XT_CELLPLUS, XT_STORE, XT_ZERO, XT_CYWDOTWLDOTDL, XT_DOLITERAL, 0x8, XT_PLUS, XT_STORE
    # >r cyw.wl.dl #12 + r@ move  cyw.wl.dl r> #12 + s" clmload" cyw.wifi.iovar! cyw.wl.ok ;
    .word XT_TO_R, XT_CYWDOTWLDOTDL, XT_DOLITERAL, 0xC, XT_PLUS, XT_R_FETCH, XT_MOVE, XT_CYWDOTWLDOTDL, XT_R_FROM, XT_DOLITERAL, 0xC, XT_PLUS
    STRING "clmload"
    .word XT_CYWDOTWIFIDOTIOVARBANG, XT_CYWDOTWLDOTOK, XT_EXIT
END CYWDOTWLDOTCLMMINUSCHUNK
# ================================================================================
# : cyw.wl.clm ( -- )   \ load the CLM blob; clmload_status must be 0
# ================================================================================
COLON "cyw.wl.clm", CYWDOTWLDOTCLM /* ( -- ) load the CLM blob; clmload_status must be 0 */
    # s" 43439A0_clm.bin" cyw.blob  2                    ( addr len flag )
    STRING "43439A0_clm.bin"
    .word XT_CYWDOTBLOB, XT_TWO
    # begin over while
1:  .word XT_OVER, XT_DOCONDBRANCH, 2f
    # >r 2dup cyw.wl.clm-max min                       ( addr len addr' n )
    .word XT_TO_R, XT_2DUP, XT_CYWDOTWLDOTCLMMINUSMAX, XT_MIN
    # dup 3 pick = r> swap if 4 or then                ( addr len addr' n flag )
    .word XT_DUP, XT_DOLITERAL, 0x3, XT_PICK, XT_EQUAL, XT_R_FROM, XT_SWAP, XT_DOCONDBRANCH, 3f, XT_FOUR, XT_OR
3:
    # over >r cyw.wl.clm-chunk  r> /string  0
    .word XT_OVER, XT_TO_R, XT_CYWDOTWLDOTCLMMINUSCHUNK, XT_R_FROM, XT_SLASHSTRING, XT_ZERO
    # repeat drop 2drop
    .word XT_DOBRANCH, 1b
2:  .word XT_DROP, XT_2DROP
    # s" clmload_status" cyw.wl.u32@ if #-267 throw then ;
    STRING "clmload_status"
    .word XT_CYWDOTWLDOTU32AT, XT_DOCONDBRANCH, 4f, XT_DOLITERAL, 0xFFFFFEF5, XT_THROW
4:  .word XT_EXIT
END CYWDOTWLDOTCLM

# ================================================================================
# variable cyw.wl.code   \ 2 chars; 0 (after reset) = XX
# ================================================================================
VARIABLE "cyw.wl.code", CYWDOTWLDOTCODE
/*
   country: abbrev[4], rev -1, ccode[4]; cyw.wl.code holds the requested code
*/
END CYWDOTWLDOTCODE
# ================================================================================
# 3 nvariable cyw.wl.cc   \ 12 bytes
# ================================================================================
NVARIABLE "cyw.wl.cc", CYWDOTWLDOTCC, 3
END CYWDOTWLDOTCC
# ================================================================================
# : cyw.wl.code$ ( -- c-addr u )
# ================================================================================
COLON "cyw.wl.code$", CYWDOTWLDOTCODEDOLLAR /* ( -- c-addr u ) */
    # cyw.wl.code @ if cyw.wl.code 2 else s" XX" then ;
    .word XT_CYWDOTWLDOTCODE, XT_FETCH, XT_DOCONDBRANCH, 1f, XT_CYWDOTWLDOTCODE, XT_TWO, XT_DOBRANCH, 2f
1:
    STRING "XX"
2:  .word XT_EXIT
END CYWDOTWLDOTCODEDOLLAR
# =================================================================================
# : (cyw.wl.cc!) ( c-addr u -- f )   \ send a 2-char country, read it back, compare
# =================================================================================
COLON "(cyw.wl.cc!)", LPARENCYWDOTWLDOTCCBANGRPAREN /* (cyw.wl.cc!) ( c-addr u -- f ) send a 2-char country, read it back, compare */
    # 2 min  cyw.wl.cc #12 0 fill  2dup cyw.wl.cc swap move  2dup cyw.wl.cc 8 + swap move
    .word XT_TWO, XT_MIN, XT_CYWDOTWLDOTCC, XT_DOLITERAL, 0xC, XT_ZERO, XT_FILL, XT_2DUP, XT_CYWDOTWLDOTCC, XT_SWAP, XT_MOVE, XT_2DUP, XT_CYWDOTWLDOTCC, XT_DOLITERAL, 0x8, XT_PLUS, XT_SWAP, XT_MOVE
    # -1 cyw.wl.cc cell+ !  cyw.wl.cc #12 s" country" cyw.wifi.iovar! 0= if 2drop false exit then
    .word XT_MINUSONE, XT_CYWDOTWLDOTCC, XT_CELLPLUS, XT_STORE, XT_CYWDOTWLDOTCC, XT_DOLITERAL, 0xC
    STRING "country"
    .word XT_CYWDOTWIFIDOTIOVARBANG, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_2DROP, XT_FALSE, XT_FINISH
1:
    # #100 ms  s" country" #12 cyw.wifi.iovar@ 0= if drop 2drop false exit then
    .word XT_DOLITERAL, 0x64, XT_MS
    STRING "country"
    .word XT_DOLITERAL, 0xC, XT_CYWDOTWIFIDOTIOVARAT, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_DROP, XT_2DROP, XT_FALSE, XT_FINISH
2:
    # 8 + 2 compare 0= ;
    .word XT_DOLITERAL, 0x8, XT_PLUS, XT_TWO, XT_COMPARE, XT_ZEROEQUAL, XT_EXIT
END LPARENCYWDOTWLDOTCCBANGRPAREN
# ================================================================================
# : cyw.wl.country-apply ( -- )   \ the requested code, or XX and throw -269
# ================================================================================
COLON "cyw.wl.country-apply", CYWDOTWLDOTCOUNTRYMINUSAPPLY /* ( -- ) the requested code, or XX and throw -269 */
    # cyw.wl.code$ (cyw.wl.cc!) if exit then
    .word XT_CYWDOTWLDOTCODEDOLLAR, XT_LPARENCYWDOTWLDOTCCBANGRPAREN, XT_DOCONDBRANCH, 1f, XT_FINISH
1:
    # 0 cyw.wl.code !  s" XX" (cyw.wl.cc!) drop  #-269 throw ;
    .word XT_ZERO, XT_CYWDOTWLDOTCODE, XT_STORE
    STRING "XX"
    .word XT_LPARENCYWDOTWLDOTCCBANGRPAREN, XT_DROP, XT_DOLITERAL, 0xFFFFFEF3, XT_THROW, XT_EXIT
END CYWDOTWLDOTCOUNTRYMINUSAPPLY

# ================================================================================
# : cyw.wl.up? ( -- f )  cyw.up? cyw.wl.radio @ and ;
# ================================================================================
COLON "cyw.wl.up?", CYWDOTWLDOTUPQ /* ( -- f ) */
/*
   radio up / down
   cyw.wl.up? is a flag, not WLC_GET_UP: with mpc 1 (the default) the firmware
   turns the radio off while idle (no AP, not joined) and GET_UP then reads 0.
*/
.word XT_CYWDOTUPQ, XT_CYWDOTWLDOTRADIO, XT_FETCH, XT_AND, XT_EXIT
END CYWDOTWLDOTUPQ
# =================================================================================
# : cyw.wl.events-off ( -- )   \ no firmware events for now: iface 0, 24 bytes of 0
# =================================================================================
COLON "cyw.wl.events-off", CYWDOTWLDOTEVENTSMINUSOFF /* ( -- ) no firmware events for now: iface 0, 24 bytes of 0 */
    # cyw.wl.buf #28 0 fill  cyw.wl.buf #28 s" bsscfg:event_msgs" cyw.wifi.iovar! cyw.wl.ok ;
    .word XT_CYWDOTWLDOTBUF, XT_DOLITERAL, 0x1C, XT_ZERO, XT_FILL, XT_CYWDOTWLDOTBUF, XT_DOLITERAL, 0x1C
    STRING "bsscfg:event_msgs"
    .word XT_CYWDOTWIFIDOTIOVARBANG, XT_CYWDOTWLDOTOK, XT_EXIT
END CYWDOTWLDOTEVENTSMINUSOFF
# ================================================================================
# : cyw.wl.up ( -- )   \ Wi-Fi radio up: CLM, country (XX unless set), WLC_UP
# ================================================================================
COLON "cyw.wl.up", CYWDOTWLDOTUP /* ( -- ) Wi-Fi radio up: CLM, country (XX unless set), WLC_UP */
    # cyw.up? 0= if #-268 throw then  cyw.wl.up? if exit then
    .word XT_CYWDOTUPQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0xFFFFFEF4, XT_THROW
1:  .word XT_CYWDOTWLDOTUPQ, XT_DOCONDBRANCH, 2f, XT_FINISH
2:
    # \ frames left from cyw.bt.up / led.on would be read as the first reply
    # \ (status -1, -267 at power-up): drain them first
    # cyw.wifi.drain  cyw.wl.clm  0 s" bus:txglom" cyw.wl.u32!  cyw.wl.country-apply
    .word XT_CYWDOTWIFIDOTDRAIN, XT_CYWDOTWLDOTCLM, XT_ZERO
    STRING "bus:txglom"
    .word XT_CYWDOTWLDOTU32BANG, XT_CYWDOTWLDOTCOUNTRYMINUSAPPLY
    # 0 cyw.wlc.set-antdiv cyw.wl.cmd!  cyw.wl.events-off
    .word XT_ZERO, XT_CYWDOTWLCDOTSETMINUSANTDIV, XT_CYWDOTWLDOTCMDBANG, XT_CYWDOTWLDOTEVENTSMINUSOFF
    # cyw.wlc.up cyw.wl.cmd  #50 ms
    .word XT_CYWDOTWLCDOTUP, XT_CYWDOTWLDOTCMD, XT_DOLITERAL, 0x32, XT_MS
    # 1 cyw.wlc.set-gmode cyw.wl.cmd!  0 cyw.wlc.set-band cyw.wl.cmd!  true cyw.wl.radio ! ;
    .word XT_ONE, XT_CYWDOTWLCDOTSETMINUSGMODE, XT_CYWDOTWLDOTCMDBANG, XT_ZERO, XT_CYWDOTWLCDOTSETMINUSBAND, XT_CYWDOTWLDOTCMDBANG, XT_TRUE, XT_CYWDOTWLDOTRADIO, XT_STORE, XT_EXIT
END CYWDOTWLDOTUP
# ================================================================================
# : cyw.wl.down ( -- )
# ================================================================================
COLON "cyw.wl.down", CYWDOTWLDOTDOWN /* ( -- ) */
    # cyw.wl.up? 0= if exit then  cyw.wlc.down cyw.wl.cmd  false cyw.wl.radio ! ;
    .word XT_CYWDOTWLDOTUPQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1:  .word XT_CYWDOTWLCDOTDOWN, XT_CYWDOTWLDOTCMD, XT_FALSE, XT_CYWDOTWLDOTRADIO, XT_STORE, XT_EXIT
END CYWDOTWLDOTDOWN

# ========================================================================================
# : cyw.wl.country! ( c-addr u -- )   \ "GB": set (now, if the radio is up); XX on refusal
# ========================================================================================
COLON "cyw.wl.country!", CYWDOTWLDOTCOUNTRYBANG /* ( c-addr u -- ) "GB": set (now, if the radio is up); XX on refusal */
/*
   country words
*/
    # dup 2 <> if 2drop #-24 throw then  cyw.wl.code swap move
    .word XT_DUP, XT_TWO, XT_NOTEQUAL, XT_DOCONDBRANCH, 1f, XT_2DROP, XT_DOLITERAL, 0xFFFFFFE8, XT_THROW
1:  .word XT_CYWDOTWLDOTCODE, XT_SWAP, XT_MOVE
    # cyw.wl.up? if cyw.wl.country-apply then ;
    .word XT_CYWDOTWLDOTUPQ, XT_DOCONDBRANCH, 2f, XT_CYWDOTWLDOTCOUNTRYMINUSAPPLY
2:  .word XT_EXIT
END CYWDOTWLDOTCOUNTRYBANG
# ================================================================================
# : cyw.wl.country. ( -- )   \ country and rev reported by the firmware
# ================================================================================
COLON "cyw.wl.country.", CYWDOTWLDOTCOUNTRYDOT /* ( -- ) country and rev reported by the firmware */
    # s" country" #12 cyw.wifi.iovar@ cyw.wl.ok  dup 8 + 2 type ."  rev " cell+ @ . ;
    STRING "country"
    .word XT_DOLITERAL, 0xC, XT_CYWDOTWIFIDOTIOVARAT, XT_CYWDOTWLDOTOK, XT_DUP, XT_DOLITERAL, 0x8, XT_PLUS, XT_TWO, XT_TYPE
    STRING " rev "
    .word XT_TYPE, XT_CELLPLUS, XT_FETCH, XT_DOT, XT_EXIT
END CYWDOTWLDOTCOUNTRYDOT
# ================================================================================
# : cyw.wl.chan-info ( ch -- u )   \ per_chan_info flags of channel ch
# ================================================================================
COLON "cyw.wl.chan-info", CYWDOTWLDOTCHANMINUSINFO /* ( ch -- u ) per_chan_info flags of channel ch */
/*
   channels: per_chan_info flags, bit 0/1 valid (hw/sw), $20 passive (listen
   only), $40 seen with $20 (meaning unknown). WLC_GET_VALID_CHANNELS also lists
   passive channels, so it is not used. With the Pico 2 W CLM, XX and GB both
   give 1-11 (12-13 passive).
*/
    # >r s" per_chan_info" cyw.wifi.name  r> over cyw.wifi.vbuf + c!   \ byte: unaligned
    .word XT_TO_R
    STRING "per_chan_info"
    .word XT_CYWDOTWIFIDOTNAME, XT_R_FROM, XT_OVER, XT_CYWDOTWIFIDOTVBUF, XT_PLUS, XT_CSTORE
    # 4 + cyw.wifi.vbuf swap  cyw.wifi.getvar cyw.wifi.get cyw.wifi.ioctl cyw.wl.ok
    .word XT_FOUR, XT_PLUS, XT_CYWDOTWIFIDOTVBUF, XT_SWAP, XT_CYWDOTWIFIDOTGETVAR, XT_CYWDOTWIFIDOTGET, XT_CYWDOTWIFIDOTIOCTL, XT_CYWDOTWLDOTOK
    # cyw.wifi.reply @ ;
    .word XT_CYWDOTWIFIDOTREPLY, XT_FETCH, XT_EXIT
END CYWDOTWLDOTCHANMINUSINFO
# ===================================================================================
# : cyw.wl.chan? ( ch -- f )   \ may the radio send on channel ch? valid, not passive
# ===================================================================================
COLON "cyw.wl.chan?", CYWDOTWLDOTCHANQ /* ( ch -- f ) may the radio send on channel ch? valid, not passive */
    # dup 1 #15 within 0= if drop false exit then  cyw.wl.chan-info $63 and 3 = ;
    .word XT_DUP, XT_ONE, XT_DOLITERAL, 0xF, XT_WITHIN, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_FALSE, XT_FINISH
1:  .word XT_CYWDOTWLDOTCHANMINUSINFO, XT_DOLITERAL, 0x63, XT_AND, XT_DOLITERAL, 0x3, XT_EQUAL, XT_EXIT
END CYWDOTWLDOTCHANQ
# ================================================================================
# : cyw.wl.channels. ( -- )   \ channels the AP may use in the current country
# ================================================================================
COLON "cyw.wl.channels.", CYWDOTWLDOTCHANNELSDOT /* ( -- ) channels the AP may use in the current country */
    # #15 1 do i cyw.wl.chan? if i . then loop ;
    .word XT_DOLITERAL, 0xF, XT_ONE, XT_DODO
1:  .word XT_I, XT_CYWDOTWLDOTCHANQ, XT_DOCONDBRANCH, 2f, XT_I, XT_DOT
2:  .word XT_DOLOOP, 1b, XT_EXIT
END CYWDOTWLDOTCHANNELSDOT
# ================================================================================
# : cyw.wl.hw. ( addr -- )   \ the 6-byte MAC address at addr, hex with colons
# ================================================================================
COLON "cyw.wl.hw.", CYWDOTWLDOTHWDOT /* ( addr -- ) the 6-byte MAC address at addr, hex with colons */
    # base @ >r hex  6 0 do dup i + c@ 0 <# # # #> type  i 5 < if [char] : emit then loop
    .word XT_BASE, XT_FETCH, XT_TO_R, XT_HEX, XT_DOLITERAL, 0x6, XT_ZERO, XT_DODO
1:  .word XT_DUP, XT_I, XT_PLUS, XT_CFETCH, XT_ZERO, XT_L_SHARP, XT_SHARP, XT_SHARP, XT_SHARP_G, XT_TYPE, XT_I, XT_DOLITERAL, 0x5, XT_LESS, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, 0x3A, XT_EMIT
2:  .word XT_DOLOOP, 1b
    # drop r> base ! ;
    .word XT_DROP, XT_R_FROM, XT_BASE, XT_STORE, XT_EXIT
END CYWDOTWLDOTHWDOT
# ================================================================================
# : cyw.wl.mac. ( -- )   \ MAC address, hex
# ================================================================================
COLON "cyw.wl.mac.", CYWDOTWLDOTMACDOT /* ( -- ) MAC address, hex */
    # s" cur_etheraddr" 6 cyw.wifi.iovar@ cyw.wl.ok cyw.wl.hw. ;
    STRING "cur_etheraddr"
    .word XT_DOLITERAL, 0x6, XT_CYWDOTWIFIDOTIOVARAT, XT_CYWDOTWLDOTOK, XT_CYWDOTWLDOTHWDOT, XT_EXIT
END CYWDOTWLDOTMACDOT

# ================================================================================
# 8 constant cyw.wl.log#
# ================================================================================
CONSTANT "cyw.wl.log#", CYWDOTWLDOTLOGHASH, 0x8
/*
   While the AP is up, cyw.wl.task (task 3) reads every frame the chip sends
   every 20 ms: once stations can join, frames arrive and must be read or the
   chip's buffers fill. cyw.wl.frame (also run by cyw.wifi.answer through
   cyw.wifi.hook) counts them and logs the join/leave events in a ring of 8.
   Data frames are dropped: there is no IP stack yet.
*/
END CYWDOTWLDOTLOGHASH
# ================================================================================
# cyw.wl.log# 5 * nvariable cyw.wl.log   \ ms, event, reason, MAC
# ================================================================================
NVARIABLE "cyw.wl.log", CYWDOTWLDOTLOG, 40
END CYWDOTWLDOTLOG
# ================================================================================
# variable cyw.wl.logn   \ events logged since power-up
# ================================================================================
VARIABLE "cyw.wl.logn", CYWDOTWLDOTLOGN
END CYWDOTWLDOTLOGN
# ================================================================================
# variable cyw.wl.frames   \ data frames received (dropped)
# ================================================================================
VARIABLE "cyw.wl.frames", CYWDOTWLDOTFRAMES
END CYWDOTWLDOTFRAMES
# ================================================================================
# variable cyw.wl.events   \ events received
# ================================================================================
VARIABLE "cyw.wl.events", CYWDOTWLDOTEVENTS
END CYWDOTWLDOTEVENTS
# ================================================================================
# : (cyw.wl.log) ( ev -- )   \ log the received event
# ================================================================================
COLON "(cyw.wl.log)", LPARENCYWDOTWLDOTLOGRPAREN /* (cyw.wl.log) ( ev -- ) log the received event */
    # cyw.wl.logn @ cyw.wl.log# 1- and 5 * cells cyw.wl.log +  >r
    .word XT_CYWDOTWLDOTLOGN, XT_FETCH, XT_CYWDOTWLDOTLOGHASH, XT_1MINUS, XT_AND, XT_DOLITERAL, 0x5, XT_STAR, XT_CELLS, XT_CYWDOTWLDOTLOG, XT_PLUS, XT_TO_R
    # tick@ #1000 / r@ !  r@ cell+ !  cyw.wifi.event  dup #36 + cyw.wifi.b@ r@ 2 cells + !
    .word XT_TICKFETCH, XT_DOLITERAL, 0x3E8, XT_SLASH, XT_R_FETCH, XT_STORE, XT_R_FETCH, XT_CELLPLUS, XT_STORE, XT_CYWDOTWIFIDOTEVENT, XT_DUP, XT_DOLITERAL, 0x24, XT_PLUS, XT_CYWDOTWIFIDOTBAT, XT_R_FETCH, XT_TWO, XT_CELLS, XT_PLUS, XT_STORE
    # #48 + r> 3 cells + 6 move  1 cyw.wl.logn +! ;
    .word XT_DOLITERAL, 0x30, XT_PLUS, XT_R_FROM, XT_DOLITERAL, 0x3, XT_CELLS, XT_PLUS, XT_DOLITERAL, 0x6, XT_MOVE, XT_ONE, XT_CYWDOTWLDOTLOGN, XT_PLUSSTORE, XT_EXIT
END LPARENCYWDOTWLDOTLOGRPAREN
# ================================================================================
# : cyw.wl.frame ( -- )   \ count the received frame; log it if it is an event
# ================================================================================
COLON "cyw.wl.frame", CYWDOTWLDOTFRAME /* ( -- ) count the received frame; log it if it is an event */
    # cyw.wifi.chan 2 = if 1 cyw.wl.frames +! exit then
    .word XT_CYWDOTWIFIDOTCHAN, XT_TWO, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_ONE, XT_CYWDOTWLDOTFRAMES, XT_PLUSSTORE, XT_FINISH
1:
    # cyw.wifi.chan 1 <> if exit then
    .word XT_CYWDOTWIFIDOTCHAN, XT_ONE, XT_NOTEQUAL, XT_DOCONDBRANCH, 2f, XT_FINISH
2:
    # cyw.wifi.event  dup #12 + cyw.wifi.bh@ $886C <> if drop exit then
    .word XT_CYWDOTWIFIDOTEVENT, XT_DUP, XT_DOLITERAL, 0xC, XT_PLUS, XT_CYWDOTWIFIDOTBHAT, XT_DOLITERAL, 0x886C, XT_NOTEQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_FINISH
3:
    # 1 cyw.wl.events +!  #28 + cyw.wifi.b@ (cyw.wl.log) ;
    .word XT_ONE, XT_CYWDOTWLDOTEVENTS, XT_PLUSSTORE, XT_DOLITERAL, 0x1C, XT_PLUS, XT_CYWDOTWIFIDOTBAT, XT_LPARENCYWDOTWLDOTLOGRPAREN, XT_EXIT
END CYWDOTWLDOTFRAME
# ================================================================================================
# : cyw.wl.events-ap ( -- )   \ events: deauth 6, assoc 8, reassoc 10, disassoc 12, authorized 136
# ================================================================================================
COLON "cyw.wl.events-ap", CYWDOTWLDOTEVENTSMINUSAP /* ( -- ) events: deauth 6, assoc 8, reassoc 10, disassoc 12, authorized 136 */
    # cyw.wl.buf #28 0 fill  $40 cyw.wl.buf 4 + c!  $15 cyw.wl.buf 5 + c!  1 cyw.wl.buf #21 + c!
    .word XT_CYWDOTWLDOTBUF, XT_DOLITERAL, 0x1C, XT_ZERO, XT_FILL, XT_DOLITERAL, 0x40, XT_CYWDOTWLDOTBUF, XT_FOUR, XT_PLUS, XT_CSTORE, XT_DOLITERAL, 0x15, XT_CYWDOTWLDOTBUF, XT_DOLITERAL, 0x5, XT_PLUS, XT_CSTORE, XT_ONE, XT_CYWDOTWLDOTBUF, XT_DOLITERAL, 0x15, XT_PLUS, XT_CSTORE
    # cyw.wl.buf #28 s" bsscfg:event_msgs" cyw.wifi.iovar! cyw.wl.ok ;
    .word XT_CYWDOTWLDOTBUF, XT_DOLITERAL, 0x1C
    STRING "bsscfg:event_msgs"
    .word XT_CYWDOTWIFIDOTIOVARBANG, XT_CYWDOTWLDOTOK, XT_EXIT
END CYWDOTWLDOTEVENTSMINUSAP
# ================================================================================
# : cyw.wl.ev$ ( ev -- c-addr u )
# ================================================================================
COLON "cyw.wl.ev$", CYWDOTWLDOTEVDOLLAR /* ( ev -- c-addr u ) */
    # case  6 of s" deauth" endof  8 of s" assoc" endof  #10 of s" reassoc" endof
    .word XT_DOLITERAL, 0x6, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP
    STRING "deauth"
    .word XT_DOBRANCH, 2f
1:  .word XT_DOLITERAL, 0x8, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_DROP
    STRING "assoc"
    .word XT_DOBRANCH, 2f
3:  .word XT_DOLITERAL, 0xA, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DROP
    STRING "reassoc"
    .word XT_DOBRANCH, 2f
4:
    # #12 of s" disassoc" endof  #136 of s" authorized" endof  s" ?" rot  endcase ;
    .word XT_DOLITERAL, 0xC, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 5f, XT_DROP
    STRING "disassoc"
    .word XT_DOBRANCH, 2f
5:  .word XT_DOLITERAL, 0x88, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 6f, XT_DROP
    STRING "authorized"
    .word XT_DOBRANCH, 2f
6:
    STRING "?"
    .word XT_ROT, XT_DROP
2:  .word XT_EXIT
END CYWDOTWLDOTEVDOLLAR
# ================================================================================
# : cyw.wl.log. ( -- )   \ the last 8 events: ms, event, reason, MAC
# ================================================================================
COLON "cyw.wl.log.", CYWDOTWLDOTLOGDOT /* ( -- ) the last 8 events: ms, event, reason, MAC */
    # cyw.wl.logn @  dup cyw.wl.log# - 0 max ?do
    .word XT_CYWDOTWLDOTLOGN, XT_FETCH, XT_DUP, XT_CYWDOTWLDOTLOGHASH, XT_MINUS, XT_ZERO, XT_MAX, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
    # i cyw.wl.log# 1- and 5 * cells cyw.wl.log +
    .word XT_I, XT_CYWDOTWLDOTLOGHASH, XT_1MINUS, XT_AND, XT_DOLITERAL, 0x5, XT_STAR, XT_CELLS, XT_CYWDOTWLDOTLOG, XT_PLUS
    # dup @ .  dup cell+ @ dup . cyw.wl.ev$ type space
    .word XT_DUP, XT_FETCH, XT_DOT, XT_DUP, XT_CELLPLUS, XT_FETCH, XT_DUP, XT_DOT, XT_CYWDOTWLDOTEVDOLLAR, XT_TYPE, XT_SPACE
    # dup 2 cells + @ .  3 cells + cyw.wl.hw. cr
    .word XT_DUP, XT_TWO, XT_CELLS, XT_PLUS, XT_FETCH, XT_DOT, XT_DOLITERAL, 0x3, XT_CELLS, XT_PLUS, XT_CYWDOTWLDOTHWDOT, XT_CR
    # loop ;
    .word XT_DOLOOP, 2b
1:  .word XT_EXIT
END CYWDOTWLDOTLOGDOT
# ================================================================================
# : cyw.wl.stats. ( -- )   \ frames and events received while the AP was up
# ================================================================================
COLON "cyw.wl.stats.", CYWDOTWLDOTSTATSDOT /* ( -- ) frames and events received while the AP was up */
    # ." frames " cyw.wl.frames @ .  ." events " cyw.wl.events @ . ;
    STRING "frames "
    .word XT_TYPE, XT_CYWDOTWLDOTFRAMES, XT_FETCH, XT_DOT
    STRING "events "
    .word XT_TYPE, XT_CYWDOTWLDOTEVENTS, XT_FETCH, XT_DOT, XT_EXIT
END CYWDOTWLDOTSTATSDOT

# ================================================================================
# 3 constant cyw.wl.task#
# ================================================================================
CONSTANT "cyw.wl.task#", CYWDOTWLDOTTASKHASH, 0x3
END CYWDOTWLDOTTASKHASH
# ================================================================================
# : (cyw.wl.poll) ( -- )   \ read every frame waiting
# ================================================================================
COLON "(cyw.wl.poll)", LPARENCYWDOTWLDOTPOLLRPAREN /* (cyw.wl.poll) ( -- ) read every frame waiting */
    # cyw.up? 0= if exit then  begin cyw.wifi.recv while cyw.wl.frame repeat ;
    .word XT_CYWDOTUPQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1:  .word XT_CYWDOTWIFIDOTRECV, XT_DOCONDBRANCH, 2f, XT_CYWDOTWLDOTFRAME, XT_DOBRANCH, 1b
2:  .word XT_EXIT
END LPARENCYWDOTWLDOTPOLLRPAREN
# ================================================================================
# : cyw.wl.task ( -- )   \ task: drain the chip's frames every 20 ms, silent
# ================================================================================
COLON "cyw.wl.task", CYWDOTWLDOTTASK /* ( -- ) task: drain the chip's frames every 20 ms, silent */
    # begin  ['] (cyw.wl.poll) ['] cyw.locked catch if drop then  #20 ms  again ;
1:  .word XT_DOXLITERAL, XT_LPARENCYWDOTWLDOTPOLLRPAREN, XT_DOXLITERAL, XT_CYWDOTLOCKED, XT_CATCH, XT_DOCONDBRANCH, 2f, XT_DROP
2:  .word XT_DOLITERAL, 0x14, XT_MS, XT_DOBRANCH, 1b, XT_EXIT
END CYWDOTWLDOTTASK
# ================================================================================
# : cyw.wl.task.on ( -- )
# ================================================================================
COLON "cyw.wl.task.on", CYWDOTWLDOTTASKDOTON /* ( -- ) */
    # cyw.wl.task# task.active? if exit then
    .word XT_CYWDOTWLDOTTASKHASH, XT_TASKDOTACTIVEQ, XT_DOCONDBRANCH, 1f, XT_FINISH
1:
    # ['] cyw.wl.task cyw.wl.task# task!  cyw.wl.task# +task  multi ;
    .word XT_DOXLITERAL, XT_CYWDOTWLDOTTASK, XT_CYWDOTWLDOTTASKHASH, XT_TASKBANG, XT_CYWDOTWLDOTTASKHASH, XT_PLUSTASK, XT_MULTI, XT_EXIT
END CYWDOTWLDOTTASKDOTON
# ================================================================================
# : cyw.wl.task.off ( -- )
# ================================================================================
COLON "cyw.wl.task.off", CYWDOTWLDOTTASKDOTOFF /* ( -- ) */
    # cyw.wl.task# task.active? if cyw.wl.task# cyw.-task then ;
    .word XT_CYWDOTWLDOTTASKHASH, XT_TASKDOTACTIVEQ, XT_DOCONDBRANCH, 1f, XT_CYWDOTWLDOTTASKHASH, XT_CYWDOTMINUSTASK
1:  .word XT_EXIT
END CYWDOTWLDOTTASKDOTOFF

# ================================================================================
# #14 nvariable cyw.wl.sta   \ u32 count, 8 MACs
# ================================================================================
NVARIABLE "cyw.wl.sta", CYWDOTWLDOTSTA, 14
/*
   stations associated now: GET_ASSOCLIST {u32 max, then max MACs}; copied
   out while the lock is held (another task's ioctl reuses cyw.wifi.rx)
*/
END CYWDOTWLDOTSTA
# ================================================================================
# : (cyw.wl.clients) ( -- f )
# ================================================================================
COLON "(cyw.wl.clients)", LPARENCYWDOTWLDOTCLIENTSRPAREN /* ( -- f ) */
    # 8 cyw.wl.sta !  cyw.wl.sta #52 cyw.wlc.get-assoclist cyw.wifi.get (cyw.wifi.ioctl)
    .word XT_DOLITERAL, 0x8, XT_CYWDOTWLDOTSTA, XT_STORE, XT_CYWDOTWLDOTSTA, XT_DOLITERAL, 0x34, XT_CYWDOTWLCDOTGETMINUSASSOCLIST, XT_CYWDOTWIFIDOTGET, XT_LPARENCYWDOTWIFIDOTIOCTLRPAREN
    # dup if cyw.wifi.reply cyw.wl.sta #52 move then ;
    .word XT_DUP, XT_DOCONDBRANCH, 1f, XT_CYWDOTWIFIDOTREPLY, XT_CYWDOTWLDOTSTA, XT_DOLITERAL, 0x34, XT_MOVE
1:  .word XT_EXIT
END LPARENCYWDOTWLDOTCLIENTSRPAREN
# =====================================================================================
# : cyw.wl.clients ( -- n )   \ stations associated (up to 8); MACs at cyw.wl.sta cell+
# =====================================================================================
COLON "cyw.wl.clients", CYWDOTWLDOTCLIENTS /* ( -- n ) stations associated (up to 8); MACs at cyw.wl.sta cell+ */
    # ['] (cyw.wl.clients) cyw.locked cyw.wl.ok  cyw.wl.sta @ 8 min ;
    .word XT_DOXLITERAL, XT_LPARENCYWDOTWLDOTCLIENTSRPAREN, XT_CYWDOTLOCKED, XT_CYWDOTWLDOTOK, XT_CYWDOTWLDOTSTA, XT_FETCH, XT_DOLITERAL, 0x8, XT_MIN, XT_EXIT
END CYWDOTWLDOTCLIENTS
# ================================================================================
# : cyw.wl.clients. ( -- )   \ MACs of the stations associated now
# ================================================================================
COLON "cyw.wl.clients.", CYWDOTWLDOTCLIENTSDOT /* ( -- ) MACs of the stations associated now */
    # cyw.wl.clients 0 ?do  cyw.wl.sta cell+ i 6 * + cyw.wl.hw. cr  loop ;
    .word XT_CYWDOTWLDOTCLIENTS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_CYWDOTWLDOTSTA, XT_CELLPLUS, XT_I, XT_DOLITERAL, 0x6, XT_STAR, XT_PLUS, XT_CYWDOTWLDOTHWDOT, XT_CR, XT_DOLOOP, 2b
1:  .word XT_EXIT
END CYWDOTWLDOTCLIENTSDOT

# ================================================================================
# #10 nvariable cyw.wl.ssid   \ u32 bsscfg index 0, u32 len, 32 bytes
# ================================================================================
NVARIABLE "cyw.wl.ssid", CYWDOTWLDOTSSID, 10
/*
   access point, open or WPA2 (AES, PSK; the firmware runs the handshake:
   idauth): AP only, on interface 0
*/
END CYWDOTWLDOTSSID
# ================================================================================
# : cyw.wl.ssid! ( c-addr u -- )
# ================================================================================
COLON "cyw.wl.ssid!", CYWDOTWLDOTSSIDBANG /* ( c-addr u -- ) */
    # cyw.wl.ssid #40 0 fill  #32 min dup cyw.wl.ssid cell+ !  cyw.wl.ssid 8 + swap move ;
    .word XT_CYWDOTWLDOTSSID, XT_DOLITERAL, 0x28, XT_ZERO, XT_FILL, XT_DOLITERAL, 0x20, XT_MIN, XT_DUP, XT_CYWDOTWLDOTSSID, XT_CELLPLUS, XT_STORE, XT_CYWDOTWLDOTSSID, XT_DOLITERAL, 0x8, XT_PLUS, XT_SWAP, XT_MOVE, XT_EXIT
END CYWDOTWLDOTSSIDBANG
# ================================================================================
# : cyw.wl.ap? ( -- f )   \ AP running?
# ================================================================================
COLON "cyw.wl.ap?", CYWDOTWLDOTAPQ /* ( -- f ) AP running? */
    # cyw.wl.up? 0= if false exit then
    .word XT_CYWDOTWLDOTUPQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FALSE, XT_FINISH
1:
    # s" bss" 8 cyw.wifi.iovar@ if @ 0<> else drop false then ;   \ name, index 0
    STRING "bss"
    .word XT_DOLITERAL, 0x8, XT_CYWDOTWIFIDOTIOVARAT, XT_DOCONDBRANCH, 2f, XT_FETCH, XT_NOTZEROEQUAL, XT_DOBRANCH, 3f
2:  .word XT_DROP, XT_FALSE
3:  .word XT_EXIT
END CYWDOTWLDOTAPQ
# ================================================================================
# variable cyw.wl.sec   \ for (cyw.wl.ap): false open, true WPA2 (cyw.wl.pmk)
# ================================================================================
VARIABLE "cyw.wl.sec", CYWDOTWLDOTSEC
END CYWDOTWLDOTSEC
# ================================================================================
# #17 nvariable cyw.wl.pmk   \ u16 len, u16 flags (1 = passphrase), 64 bytes
# ================================================================================
NVARIABLE "cyw.wl.pmk", CYWDOTWLDOTPMK, 17
END CYWDOTWLDOTPMK
# ================================================================================
# : cyw.wl.pmk! ( c-addr u -- )   \ WPA2 passphrase: 8 to 63 characters, else -24
# ================================================================================
COLON "cyw.wl.pmk!", CYWDOTWLDOTPMKBANG /* ( c-addr u -- ) WPA2 passphrase: 8 to 63 characters, else -24 */
    # dup 8 #64 within 0= if 2drop #-24 throw then
    .word XT_DUP, XT_DOLITERAL, 0x8, XT_DOLITERAL, 0x40, XT_WITHIN, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_2DROP, XT_DOLITERAL, 0xFFFFFFE8, XT_THROW
1:
    # cyw.wl.pmk #68 0 fill  dup cyw.wl.pmk c!  1 cyw.wl.pmk 2 + c!  cyw.wl.pmk 4 + swap move ;
    .word XT_CYWDOTWLDOTPMK, XT_DOLITERAL, 0x44, XT_ZERO, XT_FILL, XT_DUP, XT_CYWDOTWLDOTPMK, XT_CSTORE, XT_ONE, XT_CYWDOTWLDOTPMK, XT_TWO, XT_PLUS, XT_CSTORE, XT_CYWDOTWLDOTPMK, XT_FOUR, XT_PLUS, XT_SWAP, XT_MOVE, XT_EXIT
END CYWDOTWLDOTPMKBANG
# ================================================================================
# : (cyw.wl.ap) ( c-addr u ch -- )
# ================================================================================
COLON "(cyw.wl.ap)", LPARENCYWDOTWLDOTAPRPAREN /* ( c-addr u ch -- ) */
    # cyw.wl.up? 0= if drop 2drop #-268 throw then
    .word XT_CYWDOTWLDOTUPQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_2DROP, XT_DOLITERAL, 0xFFFFFEF4, XT_THROW
1:
    # dup cyw.wl.chan? 0= if drop 2drop #-270 throw then
    .word XT_DUP, XT_CYWDOTWLDOTCHANQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_DROP, XT_2DROP, XT_DOLITERAL, 0xFFFFFEF2, XT_THROW
2:
    # >r cyw.wl.ssid!
    .word XT_TO_R, XT_CYWDOTWLDOTSSIDBANG
    # cyw.wlc.down cyw.wl.cmd  0 0 s" bsscfg:sup_wpa" cyw.wl.2u32!
    .word XT_CYWDOTWLCDOTDOWN, XT_CYWDOTWLDOTCMD, XT_ZERO, XT_ZERO
    STRING "bsscfg:sup_wpa"
    .word XT_CYWDOTWLDOT2U32BANG
    # 0 s" apsta" cyw.wl.u32!  cyw.wlc.up cyw.wl.cmd
    .word XT_ZERO
    STRING "apsta"
    .word XT_CYWDOTWLDOTU32BANG, XT_CYWDOTWLCDOTUP, XT_CYWDOTWLDOTCMD
    # 0 cyw.wlc.set-auth cyw.wl.cmd!  1 cyw.wlc.set-ap cyw.wl.cmd!
    .word XT_ZERO, XT_CYWDOTWLCDOTSETMINUSAUTH, XT_CYWDOTWLDOTCMDBANG, XT_ONE, XT_CYWDOTWLCDOTSETMINUSAP, XT_CYWDOTWLDOTCMDBANG
    # cyw.wl.ssid #40 s" bsscfg:ssid" cyw.wifi.iovar! cyw.wl.ok
    .word XT_CYWDOTWLDOTSSID, XT_DOLITERAL, 0x28
    STRING "bsscfg:ssid"
    .word XT_CYWDOTWIFIDOTIOVARBANG, XT_CYWDOTWLDOTOK
    # r> cyw.wlc.set-channel cyw.wl.cmd!
    .word XT_R_FROM, XT_CYWDOTWLCDOTSETMINUSCHANNEL, XT_CYWDOTWLDOTCMDBANG
    # 0 cyw.wl.sec @ 4 and s" bsscfg:wsec" cyw.wl.2u32!  0 s" mfp" cyw.wl.u32!   \ AES
    .word XT_ZERO, XT_CYWDOTWLDOTSEC, XT_FETCH, XT_FOUR, XT_AND
    STRING "bsscfg:wsec"
    .word XT_CYWDOTWLDOT2U32BANG, XT_ZERO
    STRING "mfp"
    .word XT_CYWDOTWLDOTU32BANG
    # 0 cyw.wl.sec @ $84 and s" bsscfg:wpa_auth" cyw.wl.2u32!   \ WPA2 PSK, WPA PSK
    .word XT_ZERO, XT_CYWDOTWLDOTSEC, XT_FETCH, XT_DOLITERAL, 0x84, XT_AND
    STRING "bsscfg:wpa_auth"
    .word XT_CYWDOTWLDOT2U32BANG
    # cyw.wl.sec @ if  #100 ms
    .word XT_CYWDOTWLDOTSEC, XT_FETCH, XT_DOCONDBRANCH, 3f, XT_DOLITERAL, 0x64, XT_MS
    # cyw.wl.pmk #68 cyw.wlc.set-wsec-pmk cyw.wifi.set cyw.wifi.ioctl cyw.wl.ok  then
    .word XT_CYWDOTWLDOTPMK, XT_DOLITERAL, 0x44, XT_CYWDOTWLCDOTSETMINUSWSECMINUSPMK, XT_CYWDOTWIFIDOTSET, XT_CYWDOTWIFIDOTIOCTL, XT_CYWDOTWLDOTOK
3:
    # #22 s" 2g_mrate" cyw.wl.u32!   \ multicast 11 Mb/s (units of 500 kb/s)
    .word XT_DOLITERAL, 0x16
    STRING "2g_mrate"
    .word XT_CYWDOTWLDOTU32BANG
    # ['] cyw.wl.frame cyw.wifi.hook !  cyw.wl.events-ap  cyw.wl.task.on
    .word XT_DOXLITERAL, XT_CYWDOTWLDOTFRAME, XT_CYWDOTWIFIDOTHOOK, XT_STORE, XT_CYWDOTWLDOTEVENTSMINUSAP, XT_CYWDOTWLDOTTASKDOTON
    # 0 1 s" bss" cyw.wl.2u32! ;   \ BSS up: beacons start
    .word XT_ZERO, XT_ONE
    STRING "bss"
    .word XT_CYWDOTWLDOT2U32BANG, XT_EXIT
END LPARENCYWDOTWLDOTAPRPAREN
# ================================================================================
# : cyw.wl.ap ( c-addr u ch -- )   \ open AP named c-addr u on channel ch
# ================================================================================
COLON "cyw.wl.ap", CYWDOTWLDOTAP /* ( c-addr u ch -- ) open AP named c-addr u on channel ch */
    # false cyw.wl.sec !  (cyw.wl.ap) ;
    .word XT_FALSE, XT_CYWDOTWLDOTSEC, XT_STORE, XT_LPARENCYWDOTWLDOTAPRPAREN, XT_EXIT
END CYWDOTWLDOTAP
# ==================================================================================
# : cyw.wl.ap.wpa2 ( c-addr1 u1 c-addr2 u2 ch -- )   \ WPA2 AP: name 1, passphrase 2
# ==================================================================================
COLON "cyw.wl.ap.wpa2", CYWDOTWLDOTAPDOTWPA2 /* ( c-addr1 u1 c-addr2 u2 ch -- ) WPA2 AP: name 1, passphrase 2 */
    # >r cyw.wl.pmk!  true cyw.wl.sec !  r> (cyw.wl.ap) ;
    .word XT_TO_R, XT_CYWDOTWLDOTPMKBANG, XT_TRUE, XT_CYWDOTWLDOTSEC, XT_STORE, XT_R_FROM, XT_LPARENCYWDOTWLDOTAPRPAREN, XT_EXIT
END CYWDOTWLDOTAPDOTWPA2
# ================================================================================
# : cyw.wl.ap.off ( -- )   \ stop the AP, radio back up as a station
# ================================================================================
COLON "cyw.wl.ap.off", CYWDOTWLDOTAPDOTOFF /* ( -- ) stop the AP, radio back up as a station */
    # cyw.wl.task.off  0 cyw.wifi.hook !
    .word XT_CYWDOTWLDOTTASKDOTOFF, XT_ZERO, XT_CYWDOTWIFIDOTHOOK, XT_STORE
    # cyw.wl.up? 0= if exit then  cyw.wl.events-off
    .word XT_CYWDOTWLDOTUPQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1:  .word XT_CYWDOTWLDOTEVENTSMINUSOFF
    # 0 0 s" bss" cyw.wl.2u32!  0 cyw.wlc.set-ap cyw.wl.cmd!
    .word XT_ZERO, XT_ZERO
    STRING "bss"
    .word XT_CYWDOTWLDOT2U32BANG, XT_ZERO, XT_CYWDOTWLCDOTSETMINUSAP, XT_CYWDOTWLDOTCMDBANG
    # cyw.wlc.down cyw.wl.cmd  1 s" apsta" cyw.wl.u32!  cyw.wlc.up cyw.wl.cmd ;
    .word XT_CYWDOTWLCDOTDOWN, XT_CYWDOTWLDOTCMD, XT_ONE
    STRING "apsta"
    .word XT_CYWDOTWLDOTU32BANG, XT_CYWDOTWLCDOTUP, XT_CYWDOTWLDOTCMD, XT_EXIT
END CYWDOTWLDOTAPDOTOFF

