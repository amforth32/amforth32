/* SPDX-License-Identifier: GPL-3.0-only */
/* hart.doze, built with HARTN > 1: hart.receive's wait, between pauses. On
   Arm a no-op for now: the hart keeps pausing (multi-core.md: the Arm stage
   adds wfe/wfi here, as rv/words/hart-doze.s does on RISC-V). */

CODEWORD "hart.doze", HARTDOZE /* ( -- ) sleep till woken, if alone and no mail (Arm: not yet) */
    NEXT
END HARTDOZE
