.include "core/config.inc"

/* return stack: 256 cells (core default 40) for nested includes
   (lib/fs.frt fs.included; newpico2.md decision 24) */
.equ returnstack_size, 256 * cellsize

/* SysTick counts the processor clock (CLKSOURCE = 1, set by systick.init) */
.equ SYSTICK_TICKS_PER_MS, CLK_SYS_HZ / 1000

/* systick.init: CLKSOURCE | ENABLE, no TICKINT (ms runs on TIMER0;
   decision I-D3). 15 irq.on sets TICKINT for a SysTick handler. */
.equ SYSTICK_CSR_INIT, 0x05

.equ WANT_SEE , YES
.equ WANT_DEBUGGER, YES
.equ WANT_TRANSPILER, YES
.equ WANT_IGNORECASE , YES

/* QSPI NOR flash: 4K erase sectors, erased = all ones; written by
   words/flash.k (RAM) through words/flash-prims.s and words/flash.s.
   flash_cell: the unit the cache hands to flash.write (decision 72);
   the flash itself programs any 1..256 bytes within a 256-byte page. */
.equ flash_page, 4*1024
.equ flash_cell, 4
.equ flash_erased, 0xFFFFFFFF /* a word in erased flash */

/* Bring-up: the startup sends 'U' forever instead of starting Forth.
   FIRSTLIGHT=1 make all (Makefile) defines it. */
.ifndef WANT_FIRSTLIGHT
.equ WANT_FIRSTLIGHT , NO
.endif
