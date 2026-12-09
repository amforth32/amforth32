# SPDX-License-Identifier: GPL-3.0-only

.include "core/config.inc"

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

# Clocks: WANT_PLL is set in rp2350.inc (default 1: 150 MHz / 48 MHz);
# NOPLL=1 make all (Makefile) gives the 12 MHz XOSC only.
