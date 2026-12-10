# SPDX-License-Identifier: GPL-3.0-only
# Raspberry Pi Pico 2 W (RP2350), Hazard3 RISC-V core 0

.option push                # save option set
.option norvc               # don't use compressed
.option norelax             # don't relax

.globl PFA_COLD

.include "mcu/pico2/config.inc"   # most configuration options are in this file
.include "build-config.inc"
.include "mcu/pico2/rp2350.inc"   # RP2350 registers

.include "mcu/pico2/pico2.startup"

# RAM resident code (amramres, copied by pico2.startup) ---------

.section amres,"ax"
.include "mcu/pico2/words/flash.k"   # QSPI flash program / erase

# amforth --------------------------------------------

.section amforth,"ax"

.include "rv/macros.inc"    # macros for everything
.include "user.inc"         # user area configuration

STARTDICT

.include "dict_prims.inc"
.include "dict_secs.inc"
.include "dict_mcu.inc"
.include "dict_env.inc"

ENDDICT

.option pop                 # restore option set
