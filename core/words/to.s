# SPDX-License-Identifier: GPL-3.0-only

IMMED "to", TO
    .word XT_TICK
    .word XT_TO_BODY
    .word XT_STATE
    .word XT_FETCH
    .word XT_DOCONDBRANCH, PFA_DOTO1
    .word XT_COMPILE
    .word XT_DOTO
    .word XT_COMMA
    .word XT_EXIT
END TO

NOCOLON "(to)", DOTO
    .word XT_R_FROM
    .word XT_DUP
    .word XT_CELLPLUS
    .word XT_TO_R
    .word XT_FETCH
    .word XT_DOTO1
    .word XT_EXIT
END DOTO

NOCOLON "(to1)", DOTO1
    .word XT_CELLPLUS
    .word XT_DUP, XT_FETCH, XT_SWAP
    .word XT_CELLPLUS
    .word XT_CELLPLUS
    .word XT_CELLPLUS
    .word XT_FETCH
    .word XT_EXECUTE
    .word XT_EXIT
END DOTO1
