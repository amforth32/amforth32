/* SPDX-License-Identifier: GPL-3.0-only */
/* Raspberry Pi Pico 2 W (RP2350), Arm Cortex-M33 core 0: minimal image, the base
   for transpile sessions (readme.md). Built from the pico2 files (mcu/pico2/). */

.global PFA_COLD

.syntax unified
.cpu cortex-m33
.thumb

.include "mcu/pico2/rp2350.inc"   /* RP2350 registers, CLK_SYS_HZ (used by config.inc) */
.include "mcu/pico2/config.inc"
.include "build-config.inc"
.include "arm/macros.inc"

.include "user.inc"

.section .vector, "ax"
.include "mcu/pico2/vectors.s"    /* vector table, IMAGE_DEF, _start */

/* RAM resident code (amramres, copied by COLD) */
.section amres, "ax"
.include "mcu/pico2/words/flash.k"   /* QSPI flash program / erase */

.section amforth, "ax"

STARTDICT

.include "isr.s"
.include "system-m.s"

.include "dict_prims.inc"
.include "dict_secs.inc"
.include "dict_env.inc"
.include "dict_mcu.inc"

ENDDICT
