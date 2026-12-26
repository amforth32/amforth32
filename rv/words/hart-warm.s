# SPDX-License-Identifier: GPL-3.0-only
# A hart above 0 starts Forth (multi-core.md stage 5), built with
# HARTN > 1: hart_forth (rv/hart.s) sets the VM registers and a fresh
# user area, then runs hart.warm. The dictionary, pvalues and flash are
# hart 0's: none of that here. emit emit? key key? are user defers: their
# defaults go into this hart's own slots (udefer.init). A job here may
# print only through an emit it sets itself, under a lock it shares with
# the operator; key stays the operator's.

# : hart.warm ( -- )
#   #10 base !  up@ udefer.init  ['] mtpause up@ USER_PAUSE + !
#   ['] hart.serve up@ USER_XT + !
#   up@ USER_LP0 + up@ USER_LP + !
#   (rv-faults-ready) +int hart.serve ;
COLON "hart.warm", HARTWARM /* ( -- ) a hart above 0: its own warm, then hart.serve */
    .word XT_DOLITERAL, 10, XT_BASE, XT_STORE
    .word XT_UP_FETCH, XT_UDEFER_INIT
    .word XT_DOXLITERAL, XT_MTPAUSE, XT_UP_FETCH, XT_DOLITERAL, USER_PAUSE
    .word XT_PLUS, XT_STORE         /* its pause: mtpause, it switches */
    .word XT_DOXLITERAL, XT_HARTSERVE, XT_UP_FETCH, XT_DOLITERAL, USER_XT
    .word XT_PLUS, XT_STORE         /* its xt, for show.tasks: hart_forth
                                       zeroed the user area */
    .word XT_UP_FETCH, XT_DOLITERAL, USER_LP0, XT_PLUS
    .word XT_UP_FETCH, XT_DOLITERAL, USER_LP, XT_PLUS, XT_STORE
    .word XT_RVFAULTSREADY, XT_PLUSINT, XT_HARTSERVE, XT_EXIT
END HARTWARM
