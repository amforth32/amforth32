# SPDX-License-Identifier: GPL-3.0-only

.include "core/config.inc"

# return stack: 128 cells (core default 40) for nested includes (lib/fs.frt fs.included)
.equ returnstack_size, 128 * cellsize

.equ WANT_IGNORECASE , YES
.equ WANT_DEBUGGER   , YES
.equ WANT_TRANSPILER , YES
.equ WANT_HIST       , YES
.equ WANT_THROWTXT   , YES
.equ WANT_SEE        , YES


