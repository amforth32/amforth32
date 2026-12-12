# SPDX-License-Identifier: GPL-3.0-only

.include "core/config.inc"

# tasks: 8 (core default 4): operator, LED 1, USB 2, Wi-Fi drain 3, 4..7
# free. Every task area and its initialisation follow TASKN (core/amforth32.s
# .rept TASKN; init-user via init-ram; taskn). 1820 bytes each.
.set TASKN , 8

# rampool (value pool, vp0..vp.max): 32K (core default 8K)
.equ rampool_size, 32*1024

# return stack: 256 cells (core default 40) for nested includes
# (lib/fs.frt fs.included; newpico2.md decision 24)
.equ returnstack_size, 256 * cellsize

# hold buffer (pictured numeric output, per task): 256 bytes (core
# default 68) to format whole lines and fields for the network
.equ hold_size, 256

.equ WANT_IGNORECASE , YES
.equ WANT_DEBUGGER   , YES
.equ WANT_TRANSPILER , YES
.equ WANT_THROWTXT   , YES
.equ WANT_SEE        , YES

# Bring-up: the startup sends 'U' forever instead of starting Forth.
# FIRSTLIGHT=1 make all (Makefile) defines it.
.ifndef WANT_FIRSTLIGHT
.equ WANT_FIRSTLIGHT , NO
.endif

# QSPI NOR flash: 4K erase sectors, erased = all ones; written by
# words/flash.k (RAM) through words/flash-prims.s and words/flash.s.
# flash_cell: the unit the cache hands to flash.write (decision 72);
# the flash itself programs any 1..256 bytes within a 256-byte page.
.equ flash_page, 4*1024
.equ flash_cell, 4
.equ flash_erased, 0xFFFFFFFF /* a word in erased flash */

# Clocks: WANT_PLL is set in rp2350.inc (default 1: 150 MHz / 48 MHz);
# NOPLL=1 make all (Makefile) gives the 12 MHz XOSC only.
