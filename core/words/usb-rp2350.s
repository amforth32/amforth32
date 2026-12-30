# transpiling lib/pico2-usb.frt on 2026/12/13 17:24:22
# core/words/usb-rp2350.s: RP2350 only (USBCTRL registers). Included by
# arm/mcu/pico2/dict_mcu.inc and rv/mcu/pico2/dict_mcu.inc, nowhere else:
# the include line is the only guard. Unlike fslib.s (generic, used only by
# the Pico 2 so far) this code needs an RP2350. One copy for both cores
# (ITC). Source: lib/pico2/pico2-usb.frt.
# Hand edits after transpiling (redo them after any new transpile; the
# transpiler wrote none of these):
# - the terminal session before this header and the prompt after it dropped
# - nvariable counts (the transpiler wrote VARIABLE): usb.line-coding 2,
#   usb.pkt 2, usb.str-buf 16, usb.rx 64, usb.tx 64, usb.log 64

# SPDX-License-Identifier: GPL-3.0-only
# pico2-usb.frt: USB device of the Pico 2 W (RP2350 USBCTRL), CDC ACM, polled
# (no interrupts). Same source for RISC-V and Arm. Plan and names:
# newpico2.md, stage S. Upload into the RAM dictionary with amforth-shell.
# Lines under 90 chars.
# Registers from the pico-sdk RP2350 headers (usb.h, usb_dpram.h, resets.h,
# clocks.h); init order after TinyUSB (dcd_rp2040.c). The DPRAM is accessed
# with c@ / c! for packet data and with @ / ! for the aligned control words.
# usb.poll never pauses.
# S0: enumeration, the standard requests on EP0.
# S1: CDC requests (line coding, DTR / RTS), endpoints 81 / 02 / 82 enabled
# by SET_CONFIGURATION.
# S2: 256-byte rings, EP2 OUT / IN data, usb-key? usb-key usb-emit? usb-emit.
# S3: the operator on UART and USB at once (usb.start / usb.stop), usb-task
# (task 1) polls while the operator pauses; multi.

# decimal

# --- registers -----------------------------------------------------------

# ================================================================================
# $50110000 constant usb.addr-endp   \ device address, bits 6:0
# ================================================================================
CONSTANT "usb.addr-endp", USBDOTADDRMINUSENDP, 0x50110000
END USBDOTADDRMINUSENDP
# ================================================================================
# $50110040 constant usb.main-ctrl   \ CONTROLLER_EN 0, HOST_NDEVICE 1, PHY_ISO 2
# ================================================================================
CONSTANT "usb.main-ctrl", USBDOTMAINMINUSCTRL, 0x50110040
END USBDOTMAINMINUSCTRL
# ================================================================================
# $5011004c constant usb.sie-ctrl
# ================================================================================
CONSTANT "usb.sie-ctrl", USBDOTSIEMINUSCTRL, 0x5011004C
END USBDOTSIEMINUSCTRL
# ================================================================================
# $50110050 constant usb.sie-status  \ status bits: write 1 to clear
# ================================================================================
CONSTANT "usb.sie-status", USBDOTSIEMINUSSTATUS, 0x50110050
END USBDOTSIEMINUSSTATUS
# ==================================================================================
# $50110058 constant usb.buff-status \ EPn IN bit 2n, OUT bit 2n+1: write 1 to clear
# ==================================================================================
CONSTANT "usb.buff-status", USBDOTBUFFMINUSSTATUS, 0x50110058
END USBDOTBUFFMINUSSTATUS
# ================================================================================
# $50110068 constant usb.stall-arm   \ EP0 IN 0, EP0 OUT 1
# ================================================================================
CONSTANT "usb.stall-arm", USBDOTSTALLMINUSARM, 0x50110068
END USBDOTSTALLMINUSARM
# ================================================================================
# $50110074 constant usb.muxing
# ================================================================================
CONSTANT "usb.muxing", USBDOTMUXING, 0x50110074
END USBDOTMUXING
# ================================================================================
# $50110078 constant usb.pwr
# ================================================================================
CONSTANT "usb.pwr", USBDOTPWR, 0x50110078
END USBDOTPWR
# ================================================================================
# $2000 constant usb.set             \ atomic alias offsets (set / clear bits)
# ================================================================================
CONSTANT "usb.set", USBDOTSET, 0x2000
END USBDOTSET
# ================================================================================
# $3000 constant usb.clr
# ================================================================================
CONSTANT "usb.clr", USBDOTCLR, 0x3000
END USBDOTCLR

# ================================================================================
# $80000 constant usb.st-bus-reset   \ SIE_STATUS
# ================================================================================
CONSTANT "usb.st-bus-reset", USBDOTSTMINUSBUSMINUSRESET, 0x80000
END USBDOTSTMINUSBUSMINUSRESET
# ================================================================================
# $20000 constant usb.st-setup
# ================================================================================
CONSTANT "usb.st-setup", USBDOTSTMINUSSETUP, 0x20000
END USBDOTSTMINUSSETUP
# ================================================================================
# $20000000 constant usb.sie-ep0-1buf  \ SIE_CTRL: BUFF_STATUS bit per EP0 buffer
# ================================================================================
CONSTANT "usb.sie-ep0-1buf", USBDOTSIEMINUSEP0MINUS1BUF, 0x20000000
END USBDOTSIEMINUSEP0MINUS1BUF
# ================================================================================
# $10000 constant usb.sie-pullup
# ================================================================================
CONSTANT "usb.sie-pullup", USBDOTSIEMINUSPULLUP, 0x10000
END USBDOTSIEMINUSPULLUP

# ================================================================================
# $40020000 constant usb.resets      \ RESETS_RESET
# ================================================================================
CONSTANT "usb.resets", USBDOTRESETS, 0x40020000
END USBDOTRESETS
# ================================================================================
# $40020008 constant usb.reset-done
# ================================================================================
CONSTANT "usb.reset-done", USBDOTRESETMINUSDONE, 0x40020008
END USBDOTRESETMINUSDONE
# ================================================================================
# $10000000 constant usb.reset-bit   \ USBCTRL
# ================================================================================
CONSTANT "usb.reset-bit", USBDOTRESETMINUSBIT, 0x10000000
END USBDOTRESETMINUSBIT
# ====================================================================================
# $40010060 constant usb.clk-ctrl    \ CLK_USB_CTRL: ENABLE 11, AUXSRC 7:5 (0 PLL_USB)
# ====================================================================================
CONSTANT "usb.clk-ctrl", USBDOTCLKMINUSCTRL, 0x40010060
END USBDOTCLKMINUSCTRL
# ================================================================================
# $40010064 constant usb.clk-div     \ CLK_USB_DIV: INT 19:16
# ================================================================================
CONSTANT "usb.clk-div", USBDOTCLKMINUSDIV, 0x40010064
END USBDOTCLKMINUSDIV

# ================================================================================
# $50100000 constant usb.dpram
# ================================================================================
CONSTANT "usb.dpram", USBDOTDPRAM, 0x50100000
/*
   DPRAM: setup packet 0, buffer control EP0 IN $80 / OUT $84, EP0 buffer $100
*/
END USBDOTDPRAM
# ================================================================================
# $50100080 constant usb.ep0-in-bc
# ================================================================================
CONSTANT "usb.ep0-in-bc", USBDOTEP0MINUSINMINUSBC, 0x50100080
END USBDOTEP0MINUSINMINUSBC
# ================================================================================
# $50100084 constant usb.ep0-out-bc
# ================================================================================
CONSTANT "usb.ep0-out-bc", USBDOTEP0MINUSOUTMINUSBC, 0x50100084
END USBDOTEP0MINUSOUTMINUSBC
# ================================================================================
# $50100100 constant usb.ep0-buf
# ================================================================================
CONSTANT "usb.ep0-buf", USBDOTEP0MINUSBUF, 0x50100100
END USBDOTEP0MINUSBUF
# ================================================================================
# $50100008 constant usb.ep1-in-ctrl
# ================================================================================
CONSTANT "usb.ep1-in-ctrl", USBDOTEP1MINUSINMINUSCTRL, 0x50100008
/*
   endpoint control EP1 IN $08, EP2 IN $10, EP2 OUT $14; buffer control EP1 IN
   $88, EP2 IN $90, EP2 OUT $94; data buffers 64 bytes from $180
*/
END USBDOTEP1MINUSINMINUSCTRL
# ================================================================================
# $50100010 constant usb.ep2-in-ctrl
# ================================================================================
CONSTANT "usb.ep2-in-ctrl", USBDOTEP2MINUSINMINUSCTRL, 0x50100010
END USBDOTEP2MINUSINMINUSCTRL
# ================================================================================
# $50100014 constant usb.ep2-out-ctrl
# ================================================================================
CONSTANT "usb.ep2-out-ctrl", USBDOTEP2MINUSOUTMINUSCTRL, 0x50100014
END USBDOTEP2MINUSOUTMINUSCTRL
# ================================================================================
# $50100088 constant usb.ep1-in-bc
# ================================================================================
CONSTANT "usb.ep1-in-bc", USBDOTEP1MINUSINMINUSBC, 0x50100088
END USBDOTEP1MINUSINMINUSBC
# ================================================================================
# $50100090 constant usb.ep2-in-bc
# ================================================================================
CONSTANT "usb.ep2-in-bc", USBDOTEP2MINUSINMINUSBC, 0x50100090
END USBDOTEP2MINUSINMINUSBC
# ================================================================================
# $50100094 constant usb.ep2-out-bc
# ================================================================================
CONSTANT "usb.ep2-out-bc", USBDOTEP2MINUSOUTMINUSBC, 0x50100094
END USBDOTEP2MINUSOUTMINUSBC
# ================================================================================
# $180 constant usb.ep1-in-off
# ================================================================================
CONSTANT "usb.ep1-in-off", USBDOTEP1MINUSINMINUSOFF, 0x180
END USBDOTEP1MINUSINMINUSOFF
# ================================================================================
# $1c0 constant usb.ep2-out-off
# ================================================================================
CONSTANT "usb.ep2-out-off", USBDOTEP2MINUSOUTMINUSOFF, 0x1C0
END USBDOTEP2MINUSOUTMINUSOFF
# ================================================================================
# $200 constant usb.ep2-in-off
# ================================================================================
CONSTANT "usb.ep2-in-off", USBDOTEP2MINUSINMINUSOFF, 0x200
END USBDOTEP2MINUSINMINUSOFF
# ================================================================================
# $a0000000 constant usb.ep-on       \ ENABLE, INTERRUPT_PER_BUFFER
# ================================================================================
CONSTANT "usb.ep-on", USBDOTEPMINUSON, 0xA0000000
END USBDOTEPMINUSON
# ================================================================================
# 2 #26 lshift constant usb.ep-bulk   \ endpoint type bits 27:26
# ================================================================================
CONSTANT "usb.ep-bulk", USBDOTEPMINUSBULK, 0x8000000
END USBDOTEPMINUSBULK
# ================================================================================
# 3 #26 lshift constant usb.ep-intr
# ================================================================================
CONSTANT "usb.ep-intr", USBDOTEPMINUSINTR, 0xC000000
END USBDOTEPMINUSINTR
# ================================================================================
# $8000 constant usb.bc-full
# ================================================================================
CONSTANT "usb.bc-full", USBDOTBCMINUSFULL, 0x8000
END USBDOTBCMINUSFULL
# ================================================================================
# $2000 constant usb.bc-data1
# ================================================================================
CONSTANT "usb.bc-data1", USBDOTBCMINUSDATA1, 0x2000
END USBDOTBCMINUSDATA1
# ================================================================================
# $0800 constant usb.bc-stall
# ================================================================================
CONSTANT "usb.bc-stall", USBDOTBCMINUSSTALL, 0x800
END USBDOTBCMINUSSTALL
# ================================================================================
# $0400 constant usb.bc-avail
# ================================================================================
CONSTANT "usb.bc-avail", USBDOTBCMINUSAVAIL, 0x400
END USBDOTBCMINUSAVAIL

# --- state ---------------------------------------------------------------

# ================================================================================
# variable usb.addr                  \ from SET_ADDRESS
# ================================================================================
VARIABLE "usb.addr", USBDOTADDR
END USBDOTADDR
# ================================================================================
# variable usb.addr-pending          \ set the address after the status stage
# ================================================================================
VARIABLE "usb.addr-pending", USBDOTADDRMINUSPENDING
END USBDOTADDRMINUSPENDING
# ================================================================================
# variable usb.config                \ from SET_CONFIGURATION
# ================================================================================
VARIABLE "usb.config", USBDOTCONFIG
END USBDOTCONFIG
# ================================================================================
# variable usb.ep0.ptr               \ IN data stage: next byte
# ================================================================================
VARIABLE "usb.ep0.ptr", USBDOTEP0DOTPTR
END USBDOTEP0DOTPTR
# ================================================================================
# variable usb.ep0.left              \ bytes still to send
# ================================================================================
VARIABLE "usb.ep0.left", USBDOTEP0DOTLEFT
END USBDOTEP0DOTLEFT
# ================================================================================
# variable usb.ep0.pid               \ next IN packet DATA1?
# ================================================================================
VARIABLE "usb.ep0.pid", USBDOTEP0DOTPID
END USBDOTEP0DOTPID
# ================================================================================
# variable usb.ep0.zlp               \ a zero-length packet ends the data stage
# ================================================================================
VARIABLE "usb.ep0.zlp", USBDOTEP0DOTZLP
END USBDOTEP0DOTZLP
# ================================================================================
# variable usb.ep0.data?             \ IN data stage running (status OUT follows)
# ================================================================================
VARIABLE "usb.ep0.data?", USBDOTEP0DOTDATAQ
END USBDOTEP0DOTDATAQ
# ================================================================================
# variable usb.ep0.out-req           \ OUT data stage running for this request
# ================================================================================
VARIABLE "usb.ep0.out-req", USBDOTEP0DOTOUTMINUSREQ
END USBDOTEP0DOTOUTMINUSREQ
# ==================================================================================
# 2 nvariable usb.line-coding         \ CDC: baud (32), stop bits, parity, data bits
# ==================================================================================
NVARIABLE "usb.line-coding", USBDOTLINEMINUSCODING, 2
END USBDOTLINEMINUSCODING
# ================================================================================
# variable usb.lines                 \ CDC: DTR bit 0, RTS bit 1
# ================================================================================
VARIABLE "usb.lines", USBDOTLINES
END USBDOTLINES
# ================================================================================
# 2 nvariable usb.pkt                \ copy of the last setup packet (8 bytes)
# ================================================================================
NVARIABLE "usb.pkt", USBDOTPKT, 2
END USBDOTPKT
# ===================================================================================
# #16 nvariable usb.str-buf          \ string descriptor, built on request (64 bytes)
# ===================================================================================
NVARIABLE "usb.str-buf", USBDOTSTRMINUSBUF, 16
END USBDOTSTRMINUSBUF

# ================================================================================
# #256 constant usb.ring#
# ================================================================================
CONSTANT "usb.ring#", USBDOTRINGHASH, 0x100
/*
   rings: in / out are free-running counters, index = counter and 255
*/
END USBDOTRINGHASH
# ================================================================================
# #64 nvariable usb.rx               \ received from the host (EP2 OUT), 256 bytes
# ================================================================================
NVARIABLE "usb.rx", USBDOTRX, 64
END USBDOTRX
# ================================================================================
# #64 nvariable usb.tx               \ to the host (EP2 IN), 256 bytes
# ================================================================================
NVARIABLE "usb.tx", USBDOTTX, 64
END USBDOTTX
# ================================================================================
# variable usb.rx.in
# ================================================================================
VARIABLE "usb.rx.in", USBDOTRXDOTIN
END USBDOTRXDOTIN
# ================================================================================
# variable usb.rx.out
# ================================================================================
VARIABLE "usb.rx.out", USBDOTRXDOTOUT
END USBDOTRXDOTOUT
# ================================================================================
# variable usb.tx.in
# ================================================================================
VARIABLE "usb.tx.in", USBDOTTXDOTIN
END USBDOTTXDOTIN
# ================================================================================
# variable usb.tx.out
# ================================================================================
VARIABLE "usb.tx.out", USBDOTTXDOTOUT
END USBDOTTXDOTOUT
# ================================================================================
# variable usb.out.pid               \ EP2 OUT: next packet DATA1?
# ================================================================================
VARIABLE "usb.out.pid", USBDOTOUTDOTPID
END USBDOTOUTDOTPID
# ================================================================================
# variable usb.out.armed             \ EP2 OUT buffer handed to the controller
# ================================================================================
VARIABLE "usb.out.armed", USBDOTOUTDOTARMED
END USBDOTOUTDOTARMED
# ================================================================================
# variable usb.in.pid                \ EP2 IN: next packet DATA1?
# ================================================================================
VARIABLE "usb.in.pid", USBDOTINDOTPID
END USBDOTINDOTPID
# ================================================================================
# variable usb.in.busy               \ EP2 IN packet not yet taken by the host
# ================================================================================
VARIABLE "usb.in.busy", USBDOTINDOTBUSY
END USBDOTINDOTBUSY
# ================================================================================
# variable usb.in.zlp                \ last packet was 64 bytes: a ZLP ends it
# ================================================================================
VARIABLE "usb.in.zlp", USBDOTINDOTZLP
END USBDOTINDOTZLP

# ================================================================================
# variable usb.n.reset
# ================================================================================
VARIABLE "usb.n.reset", USBDOTNDOTRESET
END USBDOTNDOTRESET
# ================================================================================
# variable usb.n.setup
# ================================================================================
VARIABLE "usb.n.setup", USBDOTNDOTSETUP
END USBDOTNDOTSETUP
# ================================================================================
# variable usb.n.stall
# ================================================================================
VARIABLE "usb.n.stall", USBDOTNDOTSTALL
END USBDOTNDOTSTALL
# ================================================================================
# variable usb.n.in
# ================================================================================
VARIABLE "usb.n.in", USBDOTNDOTIN
END USBDOTNDOTIN
# ================================================================================
# variable usb.n.out
# ================================================================================
VARIABLE "usb.n.out", USBDOTNDOTOUT
END USBDOTNDOTOUT
# ================================================================================
# #64 nvariable usb.log              \ first 32 setup packets, 2 cells each
# ================================================================================
NVARIABLE "usb.log", USBDOTLOG, 64
END USBDOTLOG
# ================================================================================
# variable usb.log#
# ================================================================================
VARIABLE "usb.log#", USBDOTLOGHASH
END USBDOTLOGHASH

# --- helpers -------------------------------------------------------------

# ================================================================================
# : usb.bc! ( x a -- )  \ buffer control: other bits first, then AVAILABLE
# ================================================================================
COLON "usb.bc!", USBDOTBCBANG /* ( x a -- ) buffer control: other bits first, then AVAILABLE */
    # over usb.bc-avail invert and over !  ! ;
    .word XT_OVER, XT_USBDOTBCMINUSAVAIL, XT_INVERT, XT_AND, XT_OVER, XT_STORE, XT_STORE, XT_EXIT
END USBDOTBCBANG
# ================================================================================
# : usb>dp ( src dst n -- )  \ copy n bytes bytewise (DPRAM)
# ================================================================================
COLON "usb>dp", USB2DP /* ( src dst n -- ) copy n bytes bytewise (DPRAM) */
    # 0 ?do over i + c@ over i + c! loop 2drop ;
    .word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_OVER, XT_I, XT_PLUS, XT_CFETCH, XT_OVER, XT_I, XT_PLUS, XT_CSTORE, XT_DOLOOP, 2b
1:  .word XT_2DROP, XT_EXIT
END USB2DP
# ================================================================================
# : usb.sb ( i -- c )  usb.pkt + c@ ;            \ setup packet byte
# ================================================================================
COLON "usb.sb", USBDOTSB
.word XT_USBDOTPKT, XT_PLUS, XT_CFETCH, XT_EXIT
END USBDOTSB
# ================================================================================
# : usb.sh ( i -- u )  dup usb.sb swap 1+ usb.sb 8 lshift or ;  \ 16 bit LE
# ================================================================================
COLON "usb.sh", USBDOTSH
.word XT_DUP, XT_USBDOTSB, XT_SWAP, XT_1PLUS, XT_USBDOTSB, XT_DOLITERAL, 0x8, XT_LSHIFT, XT_OR, XT_EXIT
END USBDOTSH
# ================================================================================
# : usb.rtype ( -- c )  0 usb.sb ;
# ================================================================================
COLON "usb.rtype", USBDOTRTYPE
.word XT_ZERO, XT_USBDOTSB, XT_EXIT
END USBDOTRTYPE
# ================================================================================
# : usb.req ( -- c )  1 usb.sb ;
# ================================================================================
COLON "usb.req", USBDOTREQ
.word XT_ONE, XT_USBDOTSB, XT_EXIT
END USBDOTREQ
# ================================================================================
# : usb.wvalue ( -- u )  2 usb.sh ;
# ================================================================================
COLON "usb.wvalue", USBDOTWVALUE
.word XT_TWO, XT_USBDOTSH, XT_EXIT
END USBDOTWVALUE
# ================================================================================
# : usb.windex ( -- u )  4 usb.sh ;
# ================================================================================
COLON "usb.windex", USBDOTWINDEX
.word XT_FOUR, XT_USBDOTSH, XT_EXIT
END USBDOTWINDEX
# ================================================================================
# : usb.wlength ( -- u )  6 usb.sh ;
# ================================================================================
COLON "usb.wlength", USBDOTWLENGTH
.word XT_DOLITERAL, 0x6, XT_USBDOTSH, XT_EXIT
END USBDOTWLENGTH

# --- EP0 -----------------------------------------------------------------

# ================================================================================
# : usb.ep0.pid> ( -- x )  \ PID bits of the next IN packet, toggled
# ================================================================================
COLON "usb.ep0.pid>", USBDOTEP0DOTPID2 /* ( -- x ) PID bits of the next IN packet, toggled */
    # usb.ep0.pid @ dup 0= usb.ep0.pid !  if usb.bc-data1 else 0 then ;
    .word XT_USBDOTEP0DOTPID, XT_FETCH, XT_DUP, XT_ZEROEQUAL, XT_USBDOTEP0DOTPID, XT_STORE, XT_DOCONDBRANCH, 1f, XT_USBDOTBCMINUSDATA1, XT_DOBRANCH, 2f
1:  .word XT_ZERO
2:  .word XT_EXIT
END USBDOTEP0DOTPID2
# ================================================================================
# : usb.ep0.in ( n -- )  \ send the n bytes in the EP0 buffer
# ================================================================================
COLON "usb.ep0.in", USBDOTEP0DOTIN /* ( n -- ) send the n bytes in the EP0 buffer */
    # usb.bc-full or usb.ep0.pid> or usb.bc-avail or usb.ep0-in-bc usb.bc!
    .word XT_USBDOTBCMINUSFULL, XT_OR, XT_USBDOTEP0DOTPID2, XT_OR, XT_USBDOTBCMINUSAVAIL, XT_OR, XT_USBDOTEP0MINUSINMINUSBC, XT_USBDOTBCBANG
    # 1 usb.n.in +! ;
    .word XT_ONE, XT_USBDOTNDOTIN, XT_PLUSSTORE, XT_EXIT
END USBDOTEP0DOTIN
# ================================================================================
# : usb.ep0.packet ( -- )  \ next packet of the IN data stage
# ================================================================================
COLON "usb.ep0.packet", USBDOTEP0DOTPACKET /* ( -- ) next packet of the IN data stage */
    # usb.ep0.left @ #64 min >r
    .word XT_USBDOTEP0DOTLEFT, XT_FETCH, XT_DOLITERAL, 0x40, XT_MIN, XT_TO_R
    # usb.ep0.ptr @ usb.ep0-buf r@ usb>dp
    .word XT_USBDOTEP0DOTPTR, XT_FETCH, XT_USBDOTEP0MINUSBUF, XT_R_FETCH, XT_USB2DP
    # r@ usb.ep0.ptr +!  r@ negate usb.ep0.left +!  r> usb.ep0.in ;
    .word XT_R_FETCH, XT_USBDOTEP0DOTPTR, XT_PLUSSTORE, XT_R_FETCH, XT_NEGATE, XT_USBDOTEP0DOTLEFT, XT_PLUSSTORE, XT_R_FROM, XT_USBDOTEP0DOTIN, XT_EXIT
END USBDOTEP0DOTPACKET
# ================================================================================
# : usb.send ( addr len -- )  \ IN data stage, cut to wLength
# ================================================================================
COLON "usb.send", USBDOTSEND /* ( addr len -- ) IN data stage, cut to wLength */
    # usb.wlength min
    .word XT_USBDOTWLENGTH, XT_MIN
    # dup usb.wlength <  over #63 and 0= and  over 0<> and  usb.ep0.zlp !
    .word XT_DUP, XT_USBDOTWLENGTH, XT_LESS, XT_OVER, XT_DOLITERAL, 0x3F, XT_AND, XT_ZEROEQUAL, XT_AND, XT_OVER, XT_NOTZEROEQUAL, XT_AND, XT_USBDOTEP0DOTZLP, XT_STORE
    # usb.ep0.left !  usb.ep0.ptr !  true usb.ep0.data? !  1 usb.ep0.pid !
    .word XT_USBDOTEP0DOTLEFT, XT_STORE, XT_USBDOTEP0DOTPTR, XT_STORE, XT_TRUE, XT_USBDOTEP0DOTDATAQ, XT_STORE, XT_ONE, XT_USBDOTEP0DOTPID, XT_STORE
    # usb.ep0.packet ;
    .word XT_USBDOTEP0DOTPACKET, XT_EXIT
END USBDOTSEND
# ================================================================================
# : usb.status-in ( -- )  \ zero-length status stage IN
# ================================================================================
COLON "usb.status-in", USBDOTSTATUSMINUSIN /* ( -- ) zero-length status stage IN */
    # false usb.ep0.data? !  0 usb.ep0.left !  false usb.ep0.zlp !
    .word XT_FALSE, XT_USBDOTEP0DOTDATAQ, XT_STORE, XT_ZERO, XT_USBDOTEP0DOTLEFT, XT_STORE, XT_FALSE, XT_USBDOTEP0DOTZLP, XT_STORE
    # 1 usb.ep0.pid !  0 usb.ep0.in ;
    .word XT_ONE, XT_USBDOTEP0DOTPID, XT_STORE, XT_ZERO, XT_USBDOTEP0DOTIN, XT_EXIT
END USBDOTSTATUSMINUSIN
# ================================================================================
# : usb.status-out ( -- )  \ accept the host's zero-length status OUT
# ================================================================================
COLON "usb.status-out", USBDOTSTATUSMINUSOUT /* ( -- ) accept the host's zero-length status OUT */
    # #64 usb.bc-data1 or usb.bc-avail or usb.ep0-out-bc usb.bc! ;
    .word XT_DOLITERAL, 0x40, XT_USBDOTBCMINUSDATA1, XT_OR, XT_USBDOTBCMINUSAVAIL, XT_OR, XT_USBDOTEP0MINUSOUTMINUSBC, XT_USBDOTBCBANG, XT_EXIT
END USBDOTSTATUSMINUSOUT
# ================================================================================
# : usb.stall ( -- )  \ refuse the request
# ================================================================================
COLON "usb.stall", USBDOTSTALL /* ( -- ) refuse the request */
    # 3 usb.stall-arm !  usb.bc-stall usb.ep0-in-bc !  usb.bc-stall usb.ep0-out-bc !
    .word XT_DOLITERAL, 0x3, XT_USBDOTSTALLMINUSARM, XT_STORE, XT_USBDOTBCMINUSSTALL, XT_USBDOTEP0MINUSINMINUSBC, XT_STORE, XT_USBDOTBCMINUSSTALL, XT_USBDOTEP0MINUSOUTMINUSBC, XT_STORE
    # 1 usb.n.stall +! ;
    .word XT_ONE, XT_USBDOTNDOTSTALL, XT_PLUSSTORE, XT_EXIT
END USBDOTSTALL

# --- descriptors ---------------------------------------------------------

# ================================================================================
# create usb.dev-desc
# ================================================================================
DATA "usb.dev-desc", USBDOTDEVMINUSDESC
/*
    device: USB 2.0, class EF/02/01 (IAD), EP0 64, pid.codes 1209:0001
*/
/* This PID 1209/0001 is reserved for use in private testing. Anyone may
*/
/* assign it to their device while they're testing in-house, but it MUST
*/
/* NOT be used on any device that will be redistributed, sold, or       
*/
/* manufactured. Source code and configuration that references this     
*/
/* VID/PID should warn users that the PID is not universally unique and 
*/
/* should not be used outside test environments.                         
*/
/* See https://pid.codes/1209/0001/                                     
*/
    # #18 c, 1 c, $00 c, $02 c, $EF c, $02 c, $01 c, #64 c,
    .byte 0x12, 0x1, 0x0, 0x2, 0xEF, 0x2, 0x1, 0x40
    # $09 c, $12 c, $01 c, $00 c, $00 c, $01 c, 1 c, 2 c, 3 c, 1 c,
    .byte 0x9, 0x12, 0x1, 0x0, 0x0, 0x1, 0x1, 0x2, 0x3, 0x1

# ================================================================================
# create usb.cfg-desc
# ================================================================================
DATA "usb.cfg-desc", USBDOTCFGMINUSDESC
/*
   configuration: CDC ACM, IAD, interface 0 (comm, notification EP 81),
   interface 1 (data, bulk EP 02 out / 82 in, 64 bytes); 75 bytes
*/
    # 9 c, 2 c, #75 c, 0 c, 2 c, 1 c, 0 c, $80 c, #50 c,
    .byte 0x9, 0x2, 0x4B, 0x0, 0x2, 0x1, 0x0, 0x80, 0x32
    # 8 c, $0B c, 0 c, 2 c, 2 c, 2 c, 0 c, 0 c,
    .byte 0x8, 0xB, 0x0, 0x2, 0x2, 0x2, 0x0, 0x0
    # 9 c, 4 c, 0 c, 0 c, 1 c, 2 c, 2 c, 0 c, 0 c,
    .byte 0x9, 0x4, 0x0, 0x0, 0x1, 0x2, 0x2, 0x0, 0x0
    # 5 c, $24 c, 0 c, $10 c, $01 c,
    .byte 0x5, 0x24, 0x0, 0x10, 0x1
    # 5 c, $24 c, 1 c, 0 c, 1 c,
    .byte 0x5, 0x24, 0x1, 0x0, 0x1
    # 4 c, $24 c, 2 c, 2 c,
    .byte 0x4, 0x24, 0x2, 0x2
    # 5 c, $24 c, 6 c, 0 c, 1 c,
    .byte 0x5, 0x24, 0x6, 0x0, 0x1
    # 7 c, 5 c, $81 c, 3 c, 8 c, 0 c, #16 c,
    .byte 0x7, 0x5, 0x81, 0x3, 0x8, 0x0, 0x10
    # 9 c, 4 c, 1 c, 0 c, 2 c, $0A c, 0 c, 0 c, 0 c,
    .byte 0x9, 0x4, 0x1, 0x0, 0x2, 0xA, 0x0, 0x0, 0x0
    # 7 c, 5 c, $02 c, 2 c, #64 c, 0 c, 0 c,
    .byte 0x7, 0x5, 0x2, 0x2, 0x40, 0x0, 0x0
    # 7 c, 5 c, $82 c, 2 c, #64 c, 0 c, 0 c,
    .byte 0x7, 0x5, 0x82, 0x2, 0x40, 0x0, 0x0

# ================================================================================
# create usb.lang  4 c, 3 c, $09 c, $04 c,       \ string 0: English (US)
# ================================================================================
DATA "usb.lang", USBDOTLANG
    .byte 0x4, 0x3, 0x9, 0x4

# ================================================================================
# : usb.str ( c-addr u -- addr len )  \ ASCII as a string descriptor
# ================================================================================
COLON "usb.str", USBDOTSTR /* ( c-addr u -- addr len ) ASCII as a string descriptor */
    # #31 min  dup 2* 2 + dup usb.str-buf c!  3 usb.str-buf 1+ c!  >r
    .word XT_DOLITERAL, 0x1F, XT_MIN, XT_DUP, XT_2STAR, XT_TWO, XT_PLUS, XT_DUP, XT_USBDOTSTRMINUSBUF, XT_CSTORE, XT_DOLITERAL, 0x3, XT_USBDOTSTRMINUSBUF, XT_1PLUS, XT_CSTORE, XT_TO_R
    # 0 ?do dup i + c@ usb.str-buf 2 + i 2* + dup >r c! 0 r> 1+ c! loop
    .word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_DUP, XT_I, XT_PLUS, XT_CFETCH, XT_USBDOTSTRMINUSBUF, XT_TWO, XT_PLUS, XT_I, XT_2STAR, XT_PLUS, XT_DUP, XT_TO_R, XT_CSTORE, XT_ZERO, XT_R_FROM, XT_1PLUS, XT_CSTORE, XT_DOLOOP, 2b
1: 
    # drop usb.str-buf r> ;
    .word XT_DROP, XT_USBDOTSTRMINUSBUF, XT_R_FROM, XT_EXIT
END USBDOTSTR

# ================================================================================
# : usb.get-string ( index -- )
# ================================================================================
COLON "usb.get-string", USBDOTGETMINUSSTRING
    # case
    # 0 of usb.lang 4 usb.send endof
    .word XT_ZERO, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_USBDOTLANG, XT_FOUR, XT_USBDOTSEND, XT_DOBRANCH, 2f
1: 
    # 1 of s" AmForth" usb.str usb.send endof
    .word XT_ONE, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_DROP
    STRING "AmForth"
    .word XT_USBDOTSTR, XT_USBDOTSEND, XT_DOBRANCH, 2f
3: 
    # 2 of s" AmForth Pico 2 W" usb.str usb.send endof
    .word XT_TWO, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DROP
    STRING "AmForth Pico 2 W"
    .word XT_USBDOTSTR, XT_USBDOTSEND, XT_DOBRANCH, 2f
4: 
    # 3 of s" 0001" usb.str usb.send endof
    .word XT_DOLITERAL, 0x3, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 5f, XT_DROP
    STRING "0001"
    .word XT_USBDOTSTR, XT_USBDOTSEND, XT_DOBRANCH, 2f
5: 
    # usb.stall
    .word XT_USBDOTSTALL
    # endcase ;
    .word XT_DROP
2:  .word XT_EXIT
END USBDOTGETMINUSSTRING
# ================================================================================
# : usb.get-descriptor ( -- )
# ================================================================================
COLON "usb.get-descriptor", USBDOTGETMINUSDESCRIPTOR
    # usb.wvalue dup 8 rshift
    .word XT_USBDOTWVALUE, XT_DUP, XT_DOLITERAL, 0x8, XT_RSHIFT
    # case
    # 1 of drop usb.dev-desc #18 usb.send endof
    .word XT_ONE, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_DROP, XT_USBDOTDEVMINUSDESC, XT_DOLITERAL, 0x12, XT_USBDOTSEND, XT_DOBRANCH, 2f
1: 
    # 2 of drop usb.cfg-desc #75 usb.send endof
    .word XT_TWO, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_DROP, XT_USBDOTCFGMINUSDESC, XT_DOLITERAL, 0x4B, XT_USBDOTSEND, XT_DOBRANCH, 2f
3: 
    # 3 of $ff and usb.get-string endof
    .word XT_DOLITERAL, 0x3, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DROP, XT_DOLITERAL, 0xFF, XT_AND, XT_USBDOTGETMINUSSTRING, XT_DOBRANCH, 2f
4: 
    # nip usb.stall
    .word XT_NIP, XT_USBDOTSTALL
    # endcase ;
    .word XT_DROP
2:  .word XT_EXIT
END USBDOTGETMINUSDESCRIPTOR

# --- requests ------------------------------------------------------------

# ================================================================================
# : usb.endpoints ( -- )  \ enable EP1 IN (interrupt), EP2 OUT / IN (bulk)
# ================================================================================
COLON "usb.endpoints", USBDOTENDPOINTS /* ( -- ) enable EP1 IN (interrupt), EP2 OUT / IN (bulk) */
    # usb.ep-on usb.ep-intr or usb.ep1-in-off or usb.ep1-in-ctrl !
    .word XT_USBDOTEPMINUSON, XT_USBDOTEPMINUSINTR, XT_OR, XT_USBDOTEP1MINUSINMINUSOFF, XT_OR, XT_USBDOTEP1MINUSINMINUSCTRL, XT_STORE
    # usb.ep-on usb.ep-bulk or usb.ep2-out-off or usb.ep2-out-ctrl !
    .word XT_USBDOTEPMINUSON, XT_USBDOTEPMINUSBULK, XT_OR, XT_USBDOTEP2MINUSOUTMINUSOFF, XT_OR, XT_USBDOTEP2MINUSOUTMINUSCTRL, XT_STORE
    # usb.ep-on usb.ep-bulk or usb.ep2-in-off or usb.ep2-in-ctrl ! ;
    .word XT_USBDOTEPMINUSON, XT_USBDOTEPMINUSBULK, XT_OR, XT_USBDOTEP2MINUSINMINUSOFF, XT_OR, XT_USBDOTEP2MINUSINMINUSCTRL, XT_STORE, XT_EXIT
END USBDOTENDPOINTS
# ================================================================================
# : usb.endpoints-off ( -- )  \ as after a bus reset
# ================================================================================
COLON "usb.endpoints-off", USBDOTENDPOINTSMINUSOFF /* ( -- ) as after a bus reset */
    # 0 usb.ep1-in-ctrl !  0 usb.ep2-in-ctrl !  0 usb.ep2-out-ctrl !
    .word XT_ZERO, XT_USBDOTEP1MINUSINMINUSCTRL, XT_STORE, XT_ZERO, XT_USBDOTEP2MINUSINMINUSCTRL, XT_STORE, XT_ZERO, XT_USBDOTEP2MINUSOUTMINUSCTRL, XT_STORE
    # 0 usb.ep1-in-bc !  0 usb.ep2-in-bc !  0 usb.ep2-out-bc ! ;
    .word XT_ZERO, XT_USBDOTEP1MINUSINMINUSBC, XT_STORE, XT_ZERO, XT_USBDOTEP2MINUSINMINUSBC, XT_STORE, XT_ZERO, XT_USBDOTEP2MINUSOUTMINUSBC, XT_STORE, XT_EXIT
END USBDOTENDPOINTSMINUSOFF
# ================================================================================
# : usb.data0 ( -- )  \ EP2 back to DATA0, nothing armed or in flight
# ================================================================================
COLON "usb.data0", USBDOTDATA0 /* ( -- ) EP2 back to DATA0, nothing armed or in flight */
    # 0 usb.out.pid !  false usb.out.armed !
    .word XT_ZERO, XT_USBDOTOUTDOTPID, XT_STORE, XT_FALSE, XT_USBDOTOUTDOTARMED, XT_STORE
    # 0 usb.in.pid !  false usb.in.busy !  false usb.in.zlp ! ;
    .word XT_ZERO, XT_USBDOTINDOTPID, XT_STORE, XT_FALSE, XT_USBDOTINDOTBUSY, XT_STORE, XT_FALSE, XT_USBDOTINDOTZLP, XT_STORE, XT_EXIT
END USBDOTDATA0

# ================================================================================
# : usb.standard ( -- )
# ================================================================================
COLON "usb.standard", USBDOTSTANDARD
    # usb.req
    .word XT_USBDOTREQ
    # case
    # 6 of usb.get-descriptor endof
    .word XT_DOLITERAL, 0x6, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_USBDOTGETMINUSDESCRIPTOR, XT_DOBRANCH, 2f
1: 
    # 5 of usb.wvalue $7f and usb.addr !  true usb.addr-pending !
    .word XT_DOLITERAL, 0x5, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_USBDOTWVALUE, XT_DOLITERAL, 0x7F, XT_AND, XT_USBDOTADDR, XT_STORE, XT_TRUE, XT_USBDOTADDRMINUSPENDING, XT_STORE
         # usb.status-in endof
         .word XT_USBDOTSTATUSMINUSIN, XT_DOBRANCH, 2f
3: 
    # 9 of usb.wvalue $ff and dup usb.config !
    .word XT_DOLITERAL, 0x9, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DROP, XT_USBDOTWVALUE, XT_DOLITERAL, 0xFF, XT_AND, XT_DUP, XT_USBDOTCONFIG, XT_STORE
         # if usb.endpoints else usb.endpoints-off then  usb.data0
         .word XT_DOCONDBRANCH, 5f, XT_USBDOTENDPOINTS, XT_DOBRANCH, 6f
5:       .word XT_USBDOTENDPOINTSMINUSOFF
6:       .word XT_USBDOTDATA0
         # usb.status-in endof
         .word XT_USBDOTSTATUSMINUSIN, XT_DOBRANCH, 2f
4: 
    # 8 of usb.config 1 usb.send endof
    .word XT_DOLITERAL, 0x8, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 7f, XT_DROP, XT_USBDOTCONFIG, XT_ONE, XT_USBDOTSEND, XT_DOBRANCH, 2f
7: 
    # 0 of 0 usb.str-buf !  usb.str-buf 2 usb.send endof     \ GET_STATUS
    .word XT_ZERO, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 8f, XT_DROP, XT_ZERO, XT_USBDOTSTRMINUSBUF, XT_STORE, XT_USBDOTSTRMINUSBUF, XT_TWO, XT_USBDOTSEND, XT_DOBRANCH, 2f
8: 
    # 1 of usb.status-in endof                               \ CLEAR_FEATURE
    .word XT_ONE, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 9f, XT_DROP, XT_USBDOTSTATUSMINUSIN, XT_DOBRANCH, 2f
9: 
    # 3 of usb.status-in endof                               \ SET_FEATURE
    .word XT_DOLITERAL, 0x3, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 10f, XT_DROP, XT_USBDOTSTATUSMINUSIN, XT_DOBRANCH, 2f
10: 
    # #11 of usb.status-in endof                              \ SET_INTERFACE
    .word XT_DOLITERAL, 0xB, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 11f, XT_DROP, XT_USBDOTSTATUSMINUSIN, XT_DOBRANCH, 2f
11: 
    # #10 of 0 usb.str-buf !  usb.str-buf 1 usb.send endof    \ GET_INTERFACE
    .word XT_DOLITERAL, 0xA, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 12f, XT_DROP, XT_ZERO, XT_USBDOTSTRMINUSBUF, XT_STORE, XT_USBDOTSTRMINUSBUF, XT_ONE, XT_USBDOTSEND, XT_DOBRANCH, 2f
12: 
    # usb.stall
    .word XT_USBDOTSTALL
    # endcase ;
    .word XT_DROP
2:  .word XT_EXIT
END USBDOTSTANDARD

# ================================================================================
# : usb.out-data ( -- )  \ OUT data stage: receive up to 64 bytes on EP0
# ================================================================================
COLON "usb.out-data", USBDOTOUTMINUSDATA /* ( -- ) OUT data stage: receive up to 64 bytes on EP0 */
    # usb.req usb.ep0.out-req !
    .word XT_USBDOTREQ, XT_USBDOTEP0DOTOUTMINUSREQ, XT_STORE
    # #64 usb.bc-data1 or usb.bc-avail or usb.ep0-out-bc usb.bc! ;
    .word XT_DOLITERAL, 0x40, XT_USBDOTBCMINUSDATA1, XT_OR, XT_USBDOTBCMINUSAVAIL, XT_OR, XT_USBDOTEP0MINUSOUTMINUSBC, XT_USBDOTBCBANG, XT_EXIT
END USBDOTOUTMINUSDATA
# ================================================================================
# : usb.class ( -- )  \ CDC ACM requests (interface 0)
# ================================================================================
COLON "usb.class", USBDOTCLASS /* ( -- ) CDC ACM requests (interface 0) */
    # usb.req
    .word XT_USBDOTREQ
    # case
    # $20 of usb.out-data endof                              \ SET_LINE_CODING
    .word XT_DOLITERAL, 0x20, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_USBDOTOUTMINUSDATA, XT_DOBRANCH, 2f
1: 
    # $21 of usb.line-coding 7 usb.send endof                \ GET_LINE_CODING
    .word XT_DOLITERAL, 0x21, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_USBDOTLINEMINUSCODING, XT_DOLITERAL, 0x7, XT_USBDOTSEND, XT_DOBRANCH, 2f
3: 
    # $22 of usb.wvalue 3 and usb.lines !  usb.status-in endof  \ SET_CONTROL_LINE_STATE
    .word XT_DOLITERAL, 0x22, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DROP, XT_USBDOTWVALUE, XT_DOLITERAL, 0x3, XT_AND, XT_USBDOTLINES, XT_STORE, XT_USBDOTSTATUSMINUSIN, XT_DOBRANCH, 2f
4: 
    # $23 of usb.status-in endof                             \ SEND_BREAK
    .word XT_DOLITERAL, 0x23, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 5f, XT_DROP, XT_USBDOTSTATUSMINUSIN, XT_DOBRANCH, 2f
5: 
    # usb.stall
    .word XT_USBDOTSTALL
    # endcase ;
    .word XT_DROP
2:  .word XT_EXIT
END USBDOTCLASS
# ================================================================================
# : usb.ep0-out-done ( -- )  \ OUT data stage complete: take the data, status IN
# ================================================================================
COLON "usb.ep0-out-done", USBDOTEP0MINUSOUTMINUSDONE /* ( -- ) OUT data stage complete: take the data, status IN */
    # usb.ep0.out-req @ 0= if exit then
    .word XT_USBDOTEP0DOTOUTMINUSREQ, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1: 
    # usb.ep0.out-req @ $20 = if usb.ep0-buf usb.line-coding 7 usb>dp then
    .word XT_USBDOTEP0DOTOUTMINUSREQ, XT_FETCH, XT_DOLITERAL, 0x20, XT_EQUAL, XT_DOCONDBRANCH, 2f, XT_USBDOTEP0MINUSBUF, XT_USBDOTLINEMINUSCODING, XT_DOLITERAL, 0x7, XT_USB2DP
2: 
    # 0 usb.ep0.out-req !  usb.status-in ;
    .word XT_ZERO, XT_USBDOTEP0DOTOUTMINUSREQ, XT_STORE, XT_USBDOTSTATUSMINUSIN, XT_EXIT
END USBDOTEP0MINUSOUTMINUSDONE

# ================================================================================
# : usb.log-it ( -- )  \ keep the first 32 setup packets
# ================================================================================
COLON "usb.log-it", USBDOTLOGMINUSIT /* ( -- ) keep the first 32 setup packets */
    # usb.log# @ dup #32 < if
    .word XT_USBDOTLOGHASH, XT_FETCH, XT_DUP, XT_DOLITERAL, 0x20, XT_LESS, XT_DOCONDBRANCH, 1f
    # 2* cells usb.log +
    .word XT_2STAR, XT_CELLS, XT_USBDOTLOG, XT_PLUS
    # usb.rtype usb.req 8 lshift or usb.wvalue #16 lshift or over !
    .word XT_USBDOTRTYPE, XT_USBDOTREQ, XT_DOLITERAL, 0x8, XT_LSHIFT, XT_OR, XT_USBDOTWVALUE, XT_DOLITERAL, 0x10, XT_LSHIFT, XT_OR, XT_OVER, XT_STORE
    # usb.windex usb.wlength #16 lshift or swap cell+ !
    .word XT_USBDOTWINDEX, XT_USBDOTWLENGTH, XT_DOLITERAL, 0x10, XT_LSHIFT, XT_OR, XT_SWAP, XT_CELLPLUS, XT_STORE
    # else drop then
    .word XT_DOBRANCH, 2f
1:  .word XT_DROP
2: 
    # 1 usb.log# +! ;
    .word XT_ONE, XT_USBDOTLOGHASH, XT_PLUSSTORE, XT_EXIT
END USBDOTLOGMINUSIT

# ================================================================================
# : usb.setup ( -- )  \ a setup packet arrived
# ================================================================================
COLON "usb.setup", USBDOTSETUP /* ( -- ) a setup packet arrived */
    # usb.st-setup usb.sie-status !
    .word XT_USBDOTSTMINUSSETUP, XT_USBDOTSIEMINUSSTATUS, XT_STORE
    # usb.dpram usb.pkt 8 usb>dp
    .word XT_USBDOTDPRAM, XT_USBDOTPKT, XT_DOLITERAL, 0x8, XT_USB2DP
    # 1 usb.n.setup +!  usb.log-it
    .word XT_ONE, XT_USBDOTNDOTSETUP, XT_PLUSSTORE, XT_USBDOTLOGMINUSIT
    # 0 usb.stall-arm !  0 usb.ep0.out-req !
    .word XT_ZERO, XT_USBDOTSTALLMINUSARM, XT_STORE, XT_ZERO, XT_USBDOTEP0DOTOUTMINUSREQ, XT_STORE
    # usb.rtype $60 and
    .word XT_USBDOTRTYPE, XT_DOLITERAL, 0x60, XT_AND
    # case
    # $00 of usb.standard endof
    .word XT_DOLITERAL, 0x0, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_USBDOTSTANDARD, XT_DOBRANCH, 2f
1: 
    # $20 of usb.class endof
    .word XT_DOLITERAL, 0x20, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_DROP, XT_USBDOTCLASS, XT_DOBRANCH, 2f
3: 
    # usb.stall
    .word XT_USBDOTSTALL
    # endcase ;
    .word XT_DROP
2:  .word XT_EXIT
END USBDOTSETUP

# ================================================================================
# : usb.ep0-in-done ( -- )
# ================================================================================
COLON "usb.ep0-in-done", USBDOTEP0MINUSINMINUSDONE
    # usb.addr-pending @ if
    .word XT_USBDOTADDRMINUSPENDING, XT_FETCH, XT_DOCONDBRANCH, 1f
    # usb.addr @ usb.addr-endp !  false usb.addr-pending ! exit then
    .word XT_USBDOTADDR, XT_FETCH, XT_USBDOTADDRMINUSENDP, XT_STORE, XT_FALSE, XT_USBDOTADDRMINUSPENDING, XT_STORE, XT_FINISH
1: 
    # usb.ep0.left @ if usb.ep0.packet exit then
    .word XT_USBDOTEP0DOTLEFT, XT_FETCH, XT_DOCONDBRANCH, 2f, XT_USBDOTEP0DOTPACKET, XT_FINISH
2: 
    # usb.ep0.zlp @ if false usb.ep0.zlp !  0 usb.ep0.in exit then
    .word XT_USBDOTEP0DOTZLP, XT_FETCH, XT_DOCONDBRANCH, 3f, XT_FALSE, XT_USBDOTEP0DOTZLP, XT_STORE, XT_ZERO, XT_USBDOTEP0DOTIN, XT_FINISH
3: 
    # usb.ep0.data? @ if false usb.ep0.data? !  usb.status-out then ;
    .word XT_USBDOTEP0DOTDATAQ, XT_FETCH, XT_DOCONDBRANCH, 4f, XT_FALSE, XT_USBDOTEP0DOTDATAQ, XT_STORE, XT_USBDOTSTATUSMINUSOUT
4:  .word XT_EXIT
END USBDOTEP0MINUSINMINUSDONE

# --- EP2 data ------------------------------------------------------------

# ================================================================================
# : usb.rx# ( -- n )  usb.rx.in @ usb.rx.out @ - ;   \ bytes in the rings
# ================================================================================
COLON "usb.rx#", USBDOTRXHASH
.word XT_USBDOTRXDOTIN, XT_FETCH, XT_USBDOTRXDOTOUT, XT_FETCH, XT_MINUS, XT_EXIT
END USBDOTRXHASH
# ================================================================================
# : usb.tx# ( -- n )  usb.tx.in @ usb.tx.out @ - ;
# ================================================================================
COLON "usb.tx#", USBDOTTXHASH
.word XT_USBDOTTXDOTIN, XT_FETCH, XT_USBDOTTXDOTOUT, XT_FETCH, XT_MINUS, XT_EXIT
END USBDOTTXHASH
# ================================================================================
# : usb.pid ( var -- x )  \ PID bits from a toggle variable, toggled
# ================================================================================
COLON "usb.pid", USBDOTPID /* ( var -- x ) PID bits from a toggle variable, toggled */
    # dup @ dup 0= rot !  if usb.bc-data1 else 0 then ;
    .word XT_DUP, XT_FETCH, XT_DUP, XT_ZEROEQUAL, XT_ROT, XT_STORE, XT_DOCONDBRANCH, 1f, XT_USBDOTBCMINUSDATA1, XT_DOBRANCH, 2f
1:  .word XT_ZERO
2:  .word XT_EXIT
END USBDOTPID

# ================================================================================
# : usb.out-arm ( -- )  \ hand EP2 OUT to the controller if 64 bytes are free
# ================================================================================
COLON "usb.out-arm", USBDOTOUTMINUSARM /* ( -- ) hand EP2 OUT to the controller if 64 bytes are free */
    # usb.config @ 0=  usb.out.armed @ or  if exit then
    .word XT_USBDOTCONFIG, XT_FETCH, XT_ZEROEQUAL, XT_USBDOTOUTDOTARMED, XT_FETCH, XT_OR, XT_DOCONDBRANCH, 1f, XT_FINISH
1: 
    # usb.ring# usb.rx# - #64 < if exit then
    .word XT_USBDOTRINGHASH, XT_USBDOTRXHASH, XT_MINUS, XT_DOLITERAL, 0x40, XT_LESS, XT_DOCONDBRANCH, 2f, XT_FINISH
2: 
    # #64 usb.out.pid usb.pid or usb.bc-avail or usb.ep2-out-bc usb.bc!
    .word XT_DOLITERAL, 0x40, XT_USBDOTOUTDOTPID, XT_USBDOTPID, XT_OR, XT_USBDOTBCMINUSAVAIL, XT_OR, XT_USBDOTEP2MINUSOUTMINUSBC, XT_USBDOTBCBANG
    # true usb.out.armed ! ;
    .word XT_TRUE, XT_USBDOTOUTDOTARMED, XT_STORE, XT_EXIT
END USBDOTOUTMINUSARM
# ================================================================================
# : usb.out-done ( -- )  \ EP2 OUT packet received: into the rx ring
# ================================================================================
COLON "usb.out-done", USBDOTOUTMINUSDONE /* ( -- ) EP2 OUT packet received: into the rx ring */
    # usb.ep2-out-bc @ $3ff and
    .word XT_USBDOTEP2MINUSOUTMINUSBC, XT_FETCH, XT_DOLITERAL, 0x3FF, XT_AND
    # 0 ?do
    .word XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: 
    # usb.dpram usb.ep2-out-off + i + c@  usb.rx.in @ $ff and usb.rx + c!
    .word XT_USBDOTDPRAM, XT_USBDOTEP2MINUSOUTMINUSOFF, XT_PLUS, XT_I, XT_PLUS, XT_CFETCH, XT_USBDOTRXDOTIN, XT_FETCH, XT_DOLITERAL, 0xFF, XT_AND, XT_USBDOTRX, XT_PLUS, XT_CSTORE
    # 1 usb.rx.in +!
    .word XT_ONE, XT_USBDOTRXDOTIN, XT_PLUSSTORE
    # loop
    .word XT_DOLOOP, 2b
1: 
    # false usb.out.armed ! ;
    .word XT_FALSE, XT_USBDOTOUTDOTARMED, XT_STORE, XT_EXIT
END USBDOTOUTMINUSDONE
# ================================================================================
# : usb.in-send ( -- )  \ next EP2 IN packet from the tx ring, or a ZLP
# ================================================================================
COLON "usb.in-send", USBDOTINMINUSSEND /* ( -- ) next EP2 IN packet from the tx ring, or a ZLP */
    # usb.config @ 0=  usb.in.busy @ or  if exit then
    .word XT_USBDOTCONFIG, XT_FETCH, XT_ZEROEQUAL, XT_USBDOTINDOTBUSY, XT_FETCH, XT_OR, XT_DOCONDBRANCH, 1f, XT_FINISH
1: 
    # usb.tx# #64 min  dup 0= if
    .word XT_USBDOTTXHASH, XT_DOLITERAL, 0x40, XT_MIN, XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f
    # drop  usb.in.zlp @ 0= if exit then  false usb.in.zlp !  0
    .word XT_DROP, XT_USBDOTINDOTZLP, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_FINISH
3:  .word XT_FALSE, XT_USBDOTINDOTZLP, XT_STORE, XT_ZERO
    # else
    .word XT_DOBRANCH, 4f
2: 
    # dup 0 ?do
    .word XT_DUP, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 5f, XT_DODO
6: 
      # usb.tx.out @ $ff and usb.tx + c@  usb.dpram usb.ep2-in-off + i + c!
      .word XT_USBDOTTXDOTOUT, XT_FETCH, XT_DOLITERAL, 0xFF, XT_AND, XT_USBDOTTX, XT_PLUS, XT_CFETCH, XT_USBDOTDPRAM, XT_USBDOTEP2MINUSINMINUSOFF, XT_PLUS, XT_I, XT_PLUS, XT_CSTORE
      # 1 usb.tx.out +!
      .word XT_ONE, XT_USBDOTTXDOTOUT, XT_PLUSSTORE
    # loop
    .word XT_DOLOOP, 6b
5: 
    # dup #64 = usb.in.zlp !
    .word XT_DUP, XT_DOLITERAL, 0x40, XT_EQUAL, XT_USBDOTINDOTZLP, XT_STORE
    # then
4:  # usb.bc-full or usb.in.pid usb.pid or usb.bc-avail or usb.ep2-in-bc usb.bc!
    .word XT_USBDOTBCMINUSFULL, XT_OR, XT_USBDOTINDOTPID, XT_USBDOTPID, XT_OR, XT_USBDOTBCMINUSAVAIL, XT_OR, XT_USBDOTEP2MINUSINMINUSBC, XT_USBDOTBCBANG
    # true usb.in.busy ! ;
    .word XT_TRUE, XT_USBDOTINDOTBUSY, XT_STORE, XT_EXIT
END USBDOTINMINUSSEND

# ================================================================================
# : usb.buffs ( x -- )  \ handle BUFF_STATUS bits
# ================================================================================
COLON "usb.buffs", USBDOTBUFFS /* ( x -- ) handle BUFF_STATUS bits */
    # dup 1 and if 1 usb.buff-status !  usb.ep0-in-done then
    .word XT_DUP, XT_ONE, XT_AND, XT_DOCONDBRANCH, 1f, XT_ONE, XT_USBDOTBUFFMINUSSTATUS, XT_STORE, XT_USBDOTEP0MINUSINMINUSDONE
1: 
    # dup 2 and if 2 usb.buff-status !  1 usb.n.out +!  usb.ep0-out-done then
    .word XT_DUP, XT_TWO, XT_AND, XT_DOCONDBRANCH, 2f, XT_TWO, XT_USBDOTBUFFMINUSSTATUS, XT_STORE, XT_ONE, XT_USBDOTNDOTOUT, XT_PLUSSTORE, XT_USBDOTEP0MINUSOUTMINUSDONE
2: 
    # dup $10 and if $10 usb.buff-status !  false usb.in.busy ! then
    .word XT_DUP, XT_DOLITERAL, 0x10, XT_AND, XT_DOCONDBRANCH, 3f, XT_DOLITERAL, 0x10, XT_USBDOTBUFFMINUSSTATUS, XT_STORE, XT_FALSE, XT_USBDOTINDOTBUSY, XT_STORE
3: 
    # dup $20 and if $20 usb.buff-status !  usb.out-done then
    .word XT_DUP, XT_DOLITERAL, 0x20, XT_AND, XT_DOCONDBRANCH, 4f, XT_DOLITERAL, 0x20, XT_USBDOTBUFFMINUSSTATUS, XT_STORE, XT_USBDOTOUTMINUSDONE
4: 
    # $33 invert and ?dup if usb.buff-status ! then ;
    .word XT_DOLITERAL, 0x33, XT_INVERT, XT_AND, XT_QDUP, XT_DOCONDBRANCH, 5f, XT_USBDOTBUFFMINUSSTATUS, XT_STORE
5:  .word XT_EXIT
END USBDOTBUFFS

# ================================================================================
# : usb.state0 ( -- )  \ state after a bus reset
# ================================================================================
COLON "usb.state0", USBDOTSTATE0 /* ( -- ) state after a bus reset */
    # false usb.addr-pending !  0 usb.config !  false usb.ep0.data? !
    .word XT_FALSE, XT_USBDOTADDRMINUSPENDING, XT_STORE, XT_ZERO, XT_USBDOTCONFIG, XT_STORE, XT_FALSE, XT_USBDOTEP0DOTDATAQ, XT_STORE
    # 0 usb.ep0.left !  false usb.ep0.zlp !  0 usb.ep0.out-req !  0 usb.lines !
    .word XT_ZERO, XT_USBDOTEP0DOTLEFT, XT_STORE, XT_FALSE, XT_USBDOTEP0DOTZLP, XT_STORE, XT_ZERO, XT_USBDOTEP0DOTOUTMINUSREQ, XT_STORE, XT_ZERO, XT_USBDOTLINES, XT_STORE
    # usb.endpoints-off  usb.data0
    .word XT_USBDOTENDPOINTSMINUSOFF, XT_USBDOTDATA0
    # 0 usb.rx.in !  0 usb.rx.out !  0 usb.tx.in !  0 usb.tx.out ! ;
    .word XT_ZERO, XT_USBDOTRXDOTIN, XT_STORE, XT_ZERO, XT_USBDOTRXDOTOUT, XT_STORE, XT_ZERO, XT_USBDOTTXDOTIN, XT_STORE, XT_ZERO, XT_USBDOTTXDOTOUT, XT_STORE, XT_EXIT
END USBDOTSTATE0
# ================================================================================
# : usb.bus-reset ( -- )
# ================================================================================
COLON "usb.bus-reset", USBDOTBUSMINUSRESET
    # usb.st-bus-reset usb.sie-status !  0 usb.addr-endp !  usb.state0
    .word XT_USBDOTSTMINUSBUSMINUSRESET, XT_USBDOTSIEMINUSSTATUS, XT_STORE, XT_ZERO, XT_USBDOTADDRMINUSENDP, XT_STORE, XT_USBDOTSTATE0
    # 1 usb.n.reset +! ;
    .word XT_ONE, XT_USBDOTNDOTRESET, XT_PLUSSTORE, XT_EXIT
END USBDOTBUSMINUSRESET

# ================================================================================
# : usb.poll ( -- )  \ service the controller; never pauses
# ================================================================================
COLON "usb.poll", USBDOTPOLL /* ( -- ) service the controller; never pauses */
    # usb.sie-status @
    .word XT_USBDOTSIEMINUSSTATUS, XT_FETCH
    # dup usb.st-bus-reset and if usb.bus-reset then
    .word XT_DUP, XT_USBDOTSTMINUSBUSMINUSRESET, XT_AND, XT_DOCONDBRANCH, 1f, XT_USBDOTBUSMINUSRESET
1: 
    # usb.buff-status @ ?dup if usb.buffs then
    .word XT_USBDOTBUFFMINUSSTATUS, XT_FETCH, XT_QDUP, XT_DOCONDBRANCH, 2f, XT_USBDOTBUFFS
2: 
    # usb.st-setup and if usb.setup then
    .word XT_USBDOTSTMINUSSETUP, XT_AND, XT_DOCONDBRANCH, 3f, XT_USBDOTSETUP
3: 
    # usb.out-arm  usb.in-send ;
    .word XT_USBDOTOUTMINUSARM, XT_USBDOTINMINUSSEND, XT_EXIT
END USBDOTPOLL

# --- operator words ------------------------------------------------------

# ================================================================================
# : usb.terminal? ( -- f )  \ configured and a terminal open (DTR)
# ================================================================================
COLON "usb.terminal?", USBDOTTERMINALQ /* ( -- f ) configured and a terminal open (DTR) */
    # usb.config @ 0<>  usb.lines @ 1 and 0<> and ;
    .word XT_USBDOTCONFIG, XT_FETCH, XT_NOTZEROEQUAL, XT_USBDOTLINES, XT_FETCH, XT_ONE, XT_AND, XT_NOTZEROEQUAL, XT_AND, XT_EXIT
END USBDOTTERMINALQ
# ================================================================================
# : usb-key? ( -- f )  usb.poll usb.rx# 0<> ;
# ================================================================================
COLON "usb-key?", USBMINUSKEYQ
.word XT_USBDOTPOLL, XT_USBDOTRXHASH, XT_NOTZEROEQUAL, XT_EXIT
END USBMINUSKEYQ
# ================================================================================
# : usb-key ( -- c )  \ pause until a character is there
# ================================================================================
COLON "usb-key", USBMINUSKEY /* ( -- c ) pause until a character is there */
    # begin usb-key? 0= while pause repeat
1:  .word XT_USBMINUSKEYQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_PAUSE, XT_DOBRANCH, 1b
2: 
    # usb.rx.out @ $ff and usb.rx + c@  1 usb.rx.out +! ;
    .word XT_USBDOTRXDOTOUT, XT_FETCH, XT_DOLITERAL, 0xFF, XT_AND, XT_USBDOTRX, XT_PLUS, XT_CFETCH, XT_ONE, XT_USBDOTRXDOTOUT, XT_PLUSSTORE, XT_EXIT
END USBMINUSKEY
# ================================================================================
# : usb-emit? ( -- f )  usb.poll usb.tx# usb.ring# < ;
# ================================================================================
COLON "usb-emit?", USBMINUSEMITQ
.word XT_USBDOTPOLL, XT_USBDOTTXHASH, XT_USBDOTRINGHASH, XT_LESS, XT_EXIT
END USBMINUSEMITQ
# ================================================================================
# : usb-emit ( c -- )  \ pause while the ring is full; dropped without a terminal
# ================================================================================
COLON "usb-emit", USBMINUSEMIT /* ( c -- ) pause while the ring is full; dropped without a terminal */
    # begin usb.terminal? 0= if drop exit then usb-emit? 0= while pause repeat
1:  .word XT_USBDOTTERMINALQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_DROP, XT_FINISH
2:  .word XT_USBMINUSEMITQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_PAUSE, XT_DOBRANCH, 1b
3: 
    # usb.tx.in @ $ff and usb.tx + c!  1 usb.tx.in +! ;
    .word XT_USBDOTTXDOTIN, XT_FETCH, XT_DOLITERAL, 0xFF, XT_AND, XT_USBDOTTX, XT_PLUS, XT_CSTORE, XT_ONE, XT_USBDOTTXDOTIN, XT_PLUSSTORE, XT_EXIT
END USBMINUSEMIT

# --- operator on UART and USB at once ------------------------------------

# ================================================================================
# variable usb.s-key?                \ the actions before usb.start
# ================================================================================
VARIABLE "usb.s-key?", USBDOTSMINUSKEYQ
END USBDOTSMINUSKEYQ
# ================================================================================
# variable usb.s-key
# ================================================================================
VARIABLE "usb.s-key", USBDOTSMINUSKEY
END USBDOTSMINUSKEY
# ================================================================================
# variable usb.s-emit?
# ================================================================================
VARIABLE "usb.s-emit?", USBDOTSMINUSEMITQ
END USBDOTSMINUSEMITQ
# ================================================================================
# variable usb.s-emit
# ================================================================================
VARIABLE "usb.s-emit", USBDOTSMINUSEMIT
END USBDOTSMINUSEMIT
# ================================================================================
# : usb.op-key? ( -- f )  usb.s-key? @ execute  usb-key? or ;
# ================================================================================
COLON "usb.op-key?", USBDOTOPMINUSKEYQ
.word XT_USBDOTSMINUSKEYQ, XT_FETCH, XT_EXECUTE, XT_USBMINUSKEYQ, XT_OR, XT_EXIT
END USBDOTOPMINUSKEYQ
# ================================================================================
# : usb.op-key ( -- c )  \ from whichever side has a character
# ================================================================================
COLON "usb.op-key", USBDOTOPMINUSKEY /* ( -- c ) from whichever side has a character */
    # begin
1:  # usb.s-key? @ execute if usb.s-key @ execute exit then
    .word XT_USBDOTSMINUSKEYQ, XT_FETCH, XT_EXECUTE, XT_DOCONDBRANCH, 2f, XT_USBDOTSMINUSKEY, XT_FETCH, XT_EXECUTE, XT_FINISH
2: 
    # usb-key? if usb-key exit then
    .word XT_USBMINUSKEYQ, XT_DOCONDBRANCH, 3f, XT_USBMINUSKEY, XT_FINISH
3: 
    # pause
    .word XT_PAUSE
    # again ;
    .word XT_DOBRANCH, 1b, XT_EXIT
END USBDOTOPMINUSKEY
# ================================================================================
# : usb.op-emit? ( -- f )  usb.s-emit? @ execute ;
# ================================================================================
COLON "usb.op-emit?", USBDOTOPMINUSEMITQ
.word XT_USBDOTSMINUSEMITQ, XT_FETCH, XT_EXECUTE, XT_EXIT
END USBDOTOPMINUSEMITQ
# ================================================================================
# : usb.op-emit ( c -- )  dup usb.s-emit @ execute  usb-emit ;
# ================================================================================
COLON "usb.op-emit", USBDOTOPMINUSEMIT
.word XT_DUP, XT_USBDOTSMINUSEMIT, XT_FETCH, XT_EXECUTE, XT_USBMINUSEMIT, XT_EXIT
END USBDOTOPMINUSEMIT


# --- start / stop --------------------------------------------------------

# ================================================================================
# : usb.up? ( -- f )  \ controller out of reset
# ================================================================================
COLON "usb.up?", USBDOTUPQ /* ( -- f ) controller out of reset */
    # usb.reset-done @ usb.reset-bit and 0<> ;
    .word XT_USBDOTRESETMINUSDONE, XT_FETCH, XT_USBDOTRESETMINUSBIT, XT_AND, XT_NOTZEROEQUAL, XT_EXIT
END USBDOTUPQ
# ================================================================================
# : usb.off ( -- )  \ pull-up off: the host sees a detach
# ================================================================================
COLON "usb.off", USBDOTOFF /* ( -- ) pull-up off: the host sees a detach */
    # usb.up? if usb.sie-pullup usb.sie-ctrl usb.clr + !  5 ms then ;
    .word XT_USBDOTUPQ, XT_DOCONDBRANCH, 1f, XT_USBDOTSIEMINUSPULLUP, XT_USBDOTSIEMINUSCTRL, XT_USBDOTCLR, XT_PLUS, XT_STORE, XT_DOLITERAL, 0x5, XT_MS
1:  .word XT_EXIT
END USBDOTOFF
# ================================================================================
# : usb.clock ( -- )  \ clk_usb 48 MHz from PLL_USB
# ================================================================================
COLON "usb.clock", USBDOTCLOCK /* ( -- ) clk_usb 48 MHz from PLL_USB */
    # 0 usb.clk-ctrl !  1 #16 lshift usb.clk-div !  $800 usb.clk-ctrl ! ;
    .word XT_ZERO, XT_USBDOTCLKMINUSCTRL, XT_STORE, XT_ONE, XT_DOLITERAL, 0x10, XT_LSHIFT, XT_USBDOTCLKMINUSDIV, XT_STORE, XT_DOLITERAL, 0x800, XT_USBDOTCLKMINUSCTRL, XT_STORE, XT_EXIT
END USBDOTCLOCK
# ================================================================================
# : usb.reset ( -- )  \ USBCTRL through reset
# ================================================================================
COLON "usb.reset", USBDOTRESET /* ( -- ) USBCTRL through reset */
    # usb.reset-bit usb.resets usb.set + !
    .word XT_USBDOTRESETMINUSBIT, XT_USBDOTRESETS, XT_USBDOTSET, XT_PLUS, XT_STORE
    # usb.reset-bit usb.resets usb.clr + !
    .word XT_USBDOTRESETMINUSBIT, XT_USBDOTRESETS, XT_USBDOTCLR, XT_PLUS, XT_STORE
    # begin usb.up? until ;
1:  .word XT_USBDOTUPQ, XT_DOCONDBRANCH, 1b, XT_EXIT
END USBDOTRESET
# ================================================================================
# : usb.init ( -- )  \ device mode, VBUS forced, EP0, pull-up on
# ================================================================================
COLON "usb.init", USBDOTINIT /* ( -- ) device mode, VBUS forced, EP0, pull-up on */
    # usb.off  usb.clock  usb.reset
    .word XT_USBDOTOFF, XT_USBDOTCLOCK, XT_USBDOTRESET
    # #1024 0 do 0 usb.dpram i cells + ! loop
    .word XT_DOLITERAL, 0x400, XT_ZERO, XT_DODO
1:  .word XT_ZERO, XT_USBDOTDPRAM, XT_I, XT_CELLS, XT_PLUS, XT_STORE, XT_DOLOOP, 1b
    # $09 usb.muxing !             \ TO_PHY SOFTCON
    .word XT_DOLITERAL, 0x9, XT_USBDOTMUXING, XT_STORE
    # $0c usb.pwr !                \ VBUS_DETECT, VBUS_DETECT_OVERRIDE_EN
    .word XT_DOLITERAL, 0xC, XT_USBDOTPWR, XT_STORE
    # 1 usb.main-ctrl !            \ controller on, device, PHY isolation off
    .word XT_ONE, XT_USBDOTMAINMINUSCTRL, XT_STORE
    # usb.sie-ep0-1buf usb.sie-ctrl !
    .word XT_USBDOTSIEMINUSEP0MINUS1BUF, XT_USBDOTSIEMINUSCTRL, XT_STORE
    # usb.state0  0 usb.log# !  0 usb.line-coding !  0 usb.line-coding cell+ !
    .word XT_USBDOTSTATE0, XT_ZERO, XT_USBDOTLOGHASH, XT_STORE, XT_ZERO, XT_USBDOTLINEMINUSCODING, XT_STORE, XT_ZERO, XT_USBDOTLINEMINUSCODING, XT_CELLPLUS, XT_STORE
    # 0 usb.n.reset !  0 usb.n.setup !  0 usb.n.stall !  0 usb.n.in !  0 usb.n.out !
    .word XT_ZERO, XT_USBDOTNDOTRESET, XT_STORE, XT_ZERO, XT_USBDOTNDOTSETUP, XT_STORE, XT_ZERO, XT_USBDOTNDOTSTALL, XT_STORE, XT_ZERO, XT_USBDOTNDOTIN, XT_STORE, XT_ZERO, XT_USBDOTNDOTOUT, XT_STORE
    # usb.sie-pullup usb.sie-ctrl usb.set + ! ;
    .word XT_USBDOTSIEMINUSPULLUP, XT_USBDOTSIEMINUSCTRL, XT_USBDOTSET, XT_PLUS, XT_STORE, XT_EXIT
END USBDOTINIT

# --- test ----------------------------------------------------------------

# ================================================================================
# : usb.run ( -- )  \ poll until a key arrives on the operator
# ================================================================================
COLON "usb.run", USBDOTRUN /* ( -- ) poll until a key arrives on the operator */
    # begin usb.poll key? until key drop ;
1:  .word XT_USBDOTPOLL, XT_KEYQ, XT_DOCONDBRANCH, 1b, XT_KEY, XT_DROP, XT_EXIT
END USBDOTRUN
# ================================================================================
# : usb.echo ( -- )  \ USB in -> UART and USB out, until a key on the operator
# ================================================================================
COLON "usb.echo", USBDOTECHO /* ( -- ) USB in -> UART and USB out, until a key on the operator */
    # begin usb-key? if usb-key dup emit usb-emit then key? until key drop ;
1:  .word XT_USBMINUSKEYQ, XT_DOCONDBRANCH, 2f, XT_USBMINUSKEY, XT_DUP, XT_EMIT, XT_USBMINUSEMIT
2:  .word XT_KEYQ, XT_DOCONDBRANCH, 1b, XT_KEY, XT_DROP, XT_EXIT
END USBDOTECHO
# ================================================================================
# : usb.stats ( -- )
# ================================================================================
COLON "usb.stats", USBDOTSTATS
    # cr ." reset " usb.n.reset @ .  ." setup " usb.n.setup @ .
    .word XT_CR
    STRING "reset "
    .word XT_TYPE, XT_USBDOTNDOTRESET, XT_FETCH, XT_DOT
    STRING "setup "
    .word XT_TYPE, XT_USBDOTNDOTSETUP, XT_FETCH, XT_DOT
    # ." in " usb.n.in @ .  ." out " usb.n.out @ .  ." stall " usb.n.stall @ .
    STRING "in "
    .word XT_TYPE, XT_USBDOTNDOTIN, XT_FETCH, XT_DOT
    STRING "out "
    .word XT_TYPE, XT_USBDOTNDOTOUT, XT_FETCH, XT_DOT
    STRING "stall "
    .word XT_TYPE, XT_USBDOTNDOTSTALL, XT_FETCH, XT_DOT
    # ." addr " usb.addr-endp @ .  ." config " usb.config @ .
    STRING "addr "
    .word XT_TYPE, XT_USBDOTADDRMINUSENDP, XT_FETCH, XT_DOT
    STRING "config "
    .word XT_TYPE, XT_USBDOTCONFIG, XT_FETCH, XT_DOT
    # cr ." baud " usb.line-coding @ .  ." format " usb.line-coding cell+ @ hex.
    .word XT_CR
    STRING "baud "
    .word XT_TYPE, XT_USBDOTLINEMINUSCODING, XT_FETCH, XT_DOT
    STRING "format "
    .word XT_TYPE, XT_USBDOTLINEMINUSCODING, XT_CELLPLUS, XT_FETCH, XT_HEXDOT
    # ." lines " usb.lines @ . ;
    STRING "lines "
    .word XT_TYPE, XT_USBDOTLINES, XT_FETCH, XT_DOT, XT_EXIT
END USBDOTSTATS
# ================================================================================
# : usb.log. ( -- )  \ type|req|value  index|length
# ================================================================================
COLON "usb.log.", USBDOTLOGDOT /* ( -- ) type|req|value  index|length */
    # usb.log# @ #32 min 0 ?do
    .word XT_USBDOTLOGHASH, XT_FETCH, XT_DOLITERAL, 0x20, XT_MIN, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2: 
    # cr usb.log i 2* cells + dup @ hex. cell+ @ hex.
    .word XT_CR, XT_USBDOTLOG, XT_I, XT_2STAR, XT_CELLS, XT_PLUS, XT_DUP, XT_FETCH, XT_HEXDOT, XT_CELLPLUS, XT_FETCH, XT_HEXDOT
    # loop ;
    .word XT_DOLOOP, 2b
1:  .word XT_EXIT
END USBDOTLOGDOT

# --- start / stop the dual operator ----------------------------------------

# ================================================================================
# 1 constant usb.task#
# ================================================================================
CONSTANT "usb.task#", USBDOTTASKHASH, 0x1
END USBDOTTASKHASH
# ================================================================================
# : usb-task ( -- )  begin usb.poll pause again ;  \ keeps USB serviced in pauses
# ================================================================================
COLON "usb-task", USBMINUSTASK
1: .word XT_USBDOTPOLL, XT_PAUSE, XT_DOBRANCH, 1b, XT_EXIT
END USBMINUSTASK
# ================================================================================
# : usb.started? ( -- f )  ['] key defer@ ['] usb.op-key = ;
# ================================================================================
COLON "usb.started?", USBDOTSTARTEDQ
.word XT_DOXLITERAL, XT_KEY, XT_DEFER_FETCH, XT_DOXLITERAL, XT_USBDOTOPMINUSKEY, XT_EQUAL, XT_EXIT
END USBDOTSTARTEDQ
# ================================================================================
# : usb.start ( -- )  \ USB up, usb-task (task 1), multi, operator on both
# ================================================================================
COLON "usb.start", USBDOTSTART /* ( -- ) USB up, usb-task (task 1), multi, operator on both */
    # usb.started? if exit then
    .word XT_USBDOTSTARTEDQ, XT_DOCONDBRANCH, 1f, XT_FINISH
1: 
    # ['] key? defer@ usb.s-key? !  ['] key defer@ usb.s-key !
    .word XT_DOXLITERAL, XT_KEYQ, XT_DEFER_FETCH, XT_USBDOTSMINUSKEYQ, XT_STORE, XT_DOXLITERAL, XT_KEY, XT_DEFER_FETCH, XT_USBDOTSMINUSKEY, XT_STORE
    # ['] emit? defer@ usb.s-emit? !  ['] emit defer@ usb.s-emit !
    .word XT_DOXLITERAL, XT_EMITQ, XT_DEFER_FETCH, XT_USBDOTSMINUSEMITQ, XT_STORE, XT_DOXLITERAL, XT_EMIT, XT_DEFER_FETCH, XT_USBDOTSMINUSEMIT, XT_STORE
    # usb.init  ['] usb-task usb.task# task!  usb.task# +task  multi
    .word XT_USBDOTINIT, XT_DOXLITERAL, XT_USBMINUSTASK, XT_USBDOTTASKHASH, XT_TASKBANG, XT_USBDOTTASKHASH, XT_PLUSTASK, XT_MULTI
    # ['] usb.op-key? is key?  ['] usb.op-key is key
    .word XT_DOXLITERAL, XT_USBDOTOPMINUSKEYQ, XT_DOXLITERAL, XT_KEYQ, XT_DEFER_STORE, XT_DOXLITERAL, XT_USBDOTOPMINUSKEY, XT_DOXLITERAL, XT_KEY, XT_DEFER_STORE
    # ['] usb.op-emit? is emit?  ['] usb.op-emit is emit ;
    .word XT_DOXLITERAL, XT_USBDOTOPMINUSEMITQ, XT_DOXLITERAL, XT_EMITQ, XT_DEFER_STORE, XT_DOXLITERAL, XT_USBDOTOPMINUSEMIT, XT_DOXLITERAL, XT_EMIT, XT_DEFER_STORE, XT_EXIT
END USBDOTSTART
# ================================================================================
# : usb.stop ( -- )  \ operator back to the UART, usb-task stopped, USB detached
# ================================================================================
COLON "usb.stop", USBDOTSTOP /* ( -- ) operator back to the UART, usb-task stopped, USB detached */
    # usb.started? 0= if exit then
    .word XT_USBDOTSTARTEDQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1: 
    # usb.s-emit @ is emit  usb.s-emit? @ is emit?
    .word XT_USBDOTSMINUSEMIT, XT_FETCH, XT_DOXLITERAL, XT_EMIT, XT_DEFER_STORE, XT_USBDOTSMINUSEMITQ, XT_FETCH, XT_DOXLITERAL, XT_EMITQ, XT_DEFER_STORE
    # usb.s-key @ is key  usb.s-key? @ is key?
    .word XT_USBDOTSMINUSKEY, XT_FETCH, XT_DOXLITERAL, XT_KEY, XT_DEFER_STORE, XT_USBDOTSMINUSKEYQ, XT_FETCH, XT_DOXLITERAL, XT_KEYQ, XT_DEFER_STORE
    # usb.task# -task  usb.off ;
    .word XT_USBDOTTASKHASH, XT_MINUSTASK, XT_USBDOTOFF, XT_EXIT
END USBDOTSTOP
