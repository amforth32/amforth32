.include "core/config.inc"

/* return stack: 256 cells (core default 40) for nested includes
   (lib/fs.frt fs.included; newpico2.md decision 24) */
.equ returnstack_size, 256 * cellsize

/* SysTick counts the processor clock (CLKSOURCE = 1, set by systick.init) */
.equ SYSTICK_TICKS_PER_MS, CLK_SYS_HZ / 1000

.equ WANT_SEE , YES
.equ WANT_DEBUGGER, YES
.equ WANT_TRANSPILER, YES
.equ WANT_IGNORECASE , YES

/* Stage X: core in QSPI flash (XIP), read-only at run time
   (words/flash.s). Real flash values: 4K sectors, erased = all ones. */
.equ flash_page, 4*1024
.equ flash_erased, 0xFFFFFFFF /* a word in erased flash */

/* Bring-up: the startup sends 'U' forever instead of starting Forth.
   FIRSTLIGHT=1 make all (Makefile) defines it. */
.ifndef WANT_FIRSTLIGHT
.equ WANT_FIRSTLIGHT , NO
.endif
