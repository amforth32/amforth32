# SPDX-License-Identifier: GPL-3.0-only

.include "core/config.inc"

# return stack: 256 cells (core default 40) for nested includes
# (lib/fs.frt fs.included; newpico2.md decision 24)
.equ returnstack_size, 256 * cellsize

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
