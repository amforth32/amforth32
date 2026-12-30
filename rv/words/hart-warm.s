# transpiling rv/src/hart-warm.tpf on 2026/12/28 16:47:55

# SPDX-License-Identifier: GPL-3.0-only
# hart-warm.tpf: a hart above 0 starts Forth (multi-core.md stage 5), RISC-V.
# Built with HARTN > 1: transpiled to rv/words/hart-warm.s, included by
# rv/arch_prims.inc. Transpile it after core/src/hart.tpf, in the same
# session, on a HARTN > 1 image with empty RAM (snag 84). arm/src/hart-warm.tpf
# is the Arm one: only the faults word differs.
# hart_forth (rv/hart.s) sets the VM registers and a fresh user area, then
# runs hart.warm. The dictionary, pvalues and flash are hart 0's: none of
# that here. emit emit? key key? are user defers: their defaults go into
# this hart's own slots (udefer.init). A job here may print only through an
# emit it sets itself, under a lock it shares with the operator; key stays
# the operator's.

# ================================================================================
# : hart.warm \# ( -- ) a hart above 0: its own warm, then hart.serve
# ================================================================================
COLON "hart.warm", HARTDOTWARM /* ( -- ) a hart above 0: its own warm, then hart.serve */
    # #10 base !
    .word XT_DOLITERAL, 0xA, XT_BASE, XT_STORE
    # up@ udefer.init
    .word XT_UP_FETCH, XT_UDEFER_INIT
    # ['] mtpause up@ symbol USER_PAUSE + ! \ its pause: mtpause, it switches
    .word XT_DOXLITERAL, XT_MTPAUSE, XT_UP_FETCH, XT_DOLITERAL, USER_PAUSE, XT_PLUS, XT_STORE
    # \ its xt, for show.tasks: hart_forth zeroed the user area
    # ['] hart.serve up@ symbol USER_XT + !
    .word XT_DOXLITERAL, XT_HARTDOTSERVE, XT_UP_FETCH, XT_DOLITERAL, USER_XT, XT_PLUS, XT_STORE
    # up@ symbol USER_LP0 + up@ symbol USER_LP + !
    .word XT_UP_FETCH, XT_DOLITERAL, USER_LP0, XT_PLUS, XT_UP_FETCH, XT_DOLITERAL, USER_LP, XT_PLUS, XT_STORE
    # (rv-faults-ready) +int hart.serve ;
    .word XT_RVFAULTSREADY, XT_PLUSINT, XT_HARTDOTSERVE, XT_EXIT
END HARTDOTWARM
