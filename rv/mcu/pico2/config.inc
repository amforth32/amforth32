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

# Stage X: core in QSPI flash (XIP), read-only at run time
# (words/flash.s). Real flash values: 4K sectors, erased = all ones.
.equ flash_page, 4*1024
.equ flash_erased, 0xFFFFFFFF /* a word in erased flash */

# Clocks: WANT_PLL is set in rp2350.inc (default 1: 150 MHz / 48 MHz);
# NOPLL=1 make all (Makefile) gives the 12 MHz XOSC only.
