# SPDX-License-Identifier: GPL-3.0-only
# Words on the harts (multi-core.md), built with HARTN > 1. hart# ( -- h )
# is per architecture (rv/words/hart-num.s).

# : hart@ ( h -- a ) hart_size * HARTS + ;
COLON "hart@", HARTAT /* ( h -- a ) the block of hart h, as task@ for tasks */
    .word XT_DOLITERAL, hart_size, XT_STAR
    .word XT_DOLITERAL, RAM_lower_HARTS, XT_PLUS, XT_EXIT
END HARTAT

# : hart? ( h -- f ) hart@ HART_STARTED + @ ;
COLON "hart?", HARTQ /* ( h -- f ) has hart h started */
    .word XT_HARTAT, XT_DOLITERAL, HART_STARTED, XT_PLUS, XT_FETCH, XT_EXIT
END HARTQ
