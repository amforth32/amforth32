# transpiling core/src/harts.f on 2026/12/23 23:07:24

# \# # SPDX-License-Identifier: GPL-3.0-only
# harts.f: show.harts, a line for each hart. Built with HARTN > 1:
# transpiled to core/words/harts.s, included by core/dict_secs.inc after
# hart.s. The fields are the hart block's (core/config.inc HART_...).
# $4A is J and $49 is I: amforth-shell lowercases [char] J and [char] I
# (snag 90).

# ================================================================================
# :~ hart.field \# ( u-hart u-offset -- a-field ) a field of a hart's block
# ================================================================================
NOCOLON "hart.field", HARTDOTFIELD /* ( u-hart u-offset -- a-field ) a field of a hart's block */
    # swap hart@ + ;
    .word XT_SWAP, XT_HARTAT, XT_PLUS, XT_EXIT
END HARTDOTFIELD

# =================================================================================
# :~ hart.running \# ( u-hart -- c-state ) J running a job, F waiting in hart.serve
# =================================================================================
NOCOLON "hart.running", HARTDOTRUNNING /* ( u-hart -- c-state ) J running a job, F waiting in hart.serve */
    # symbol HART_JOB hart.field @ if $4A else [char] F then ;
    .word XT_DOLITERAL, HART_JOB, XT_HARTDOTFIELD, XT_FETCH, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0x4A, XT_DOBRANCH, 2f
1:  .word XT_DOLITERAL, 0x46
2:  .word XT_EXIT
END HARTDOTRUNNING

# ================================================================================
# :~ hart.state \# ( u-hart -- c-state ) O P J F I or - , see show.harts
# ================================================================================
NOCOLON "hart.state", HARTDOTSTATE /* ( u-hart -- c-state ) O P J F I or - , see show.harts */
    # dup 0= if drop [char] O exit then
    .word XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_DOLITERAL, 0x4F, XT_FINISH
1:
    # dup symbol HART_PARKED hart.field @ if drop [char] P exit then
    .word XT_DUP, XT_DOLITERAL, HART_PARKED, XT_HARTDOTFIELD, XT_FETCH, XT_DOCONDBRANCH, 2f, XT_DROP, XT_DOLITERAL, 0x50, XT_FINISH
2:
    # dup symbol HART_FORTH hart.field @ if hart.running exit then
    .word XT_DUP, XT_DOLITERAL, HART_FORTH, XT_HARTDOTFIELD, XT_FETCH, XT_DOCONDBRANCH, 3f, XT_HARTDOTRUNNING, XT_FINISH
3:
    # symbol HART_STARTED hart.field @ if $49 else [char] - then ;
    .word XT_DOLITERAL, HART_STARTED, XT_HARTDOTFIELD, XT_FETCH, XT_DOCONDBRANCH, 4f, XT_DOLITERAL, 0x49, XT_DOBRANCH, 5f
4:  .word XT_DOLITERAL, 0x2D
5:  .word XT_EXIT
END HARTDOTSTATE

# ================================================================================
# :~ hart.mail \# ( u-hart -- u-cells ) cells waiting in its inbox
# ================================================================================
NOCOLON "hart.mail", HARTDOTMAIL /* ( u-hart -- u-cells ) cells waiting in its inbox */
    # dup symbol HART_IN_TAIL hart.field @
    .word XT_DUP, XT_DOLITERAL, HART_IN_TAIL, XT_HARTDOTFIELD, XT_FETCH
    # swap symbol HART_IN_HEAD hart.field @ - ;
    .word XT_SWAP, XT_DOLITERAL, HART_IN_HEAD, XT_HARTDOTFIELD, XT_FETCH, XT_MINUS, XT_EXIT
END HARTDOTMAIL

# ================================================================================
# :~ hart.job \# ( u-hart -- xt|0 ) the xt it runs; for hart.call the one called
# ================================================================================
NOCOLON "hart.job", HARTDOTJOB /* ( u-hart -- xt|0 ) the xt it runs; for hart.call the one called */
    # dup symbol HART_JOB hart.field @
    .word XT_DUP, XT_DOLITERAL, HART_JOB, XT_HARTDOTFIELD, XT_FETCH
    # dup ['] (hart.call) = if drop symbol HART_CALL_XT hart.field @ exit then
    .word XT_DUP, XT_DOXLITERAL, XT_PHARTCALL, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_DOLITERAL, HART_CALL_XT, XT_HARTDOTFIELD, XT_FETCH, XT_FINISH
1:
    # nip ;
    .word XT_NIP, XT_EXIT
END HARTDOTJOB

# ================================================================================
# :~ hart.show \# ( u-hart -- ) one line of show.harts
# ================================================================================
NOCOLON "hart.show", HARTDOTSHOW /* ( u-hart -- ) one line of show.harts */
    # dup . dup hart@ hex.
    .word XT_DUP, XT_DOT, XT_DUP, XT_HARTAT, XT_HEXDOT
    # dup hart.state emit space
    .word XT_DUP, XT_HARTDOTSTATE, XT_EMIT, XT_SPACE
    # dup hart.mail 3 u.r space
    .word XT_DUP, XT_HARTDOTMAIL, XT_DOLITERAL, 0x3, XT_UDOTR, XT_SPACE
    # dup symbol HART_ERROR hart.field @ .
    .word XT_DUP, XT_DOLITERAL, HART_ERROR, XT_HARTDOTFIELD, XT_FETCH, XT_DOT
    # dup 0= if drop ." (the operator)" cr exit then
    .word XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP
    STRING "(the operator)"
    .word XT_TYPE, XT_CR, XT_FINISH
1:
    # hart.job ?dup if xt>string type then cr ;
    .word XT_HARTDOTJOB, XT_QDUP, XT_DOCONDBRANCH, 2f, XT_XT2STRING, XT_TYPE
2:  .word XT_CR, XT_EXIT
END HARTDOTSHOW

# ================================================================================
# : show.harts \# ( -- ) a line for each hart: state, inbox, last throw, job
# ================================================================================
COLON "show.harts", SHOWDOTHARTS /* ( -- ) a line for each hart: state, inbox, last throw, job */
    # s" state: O operator, J job, F waiting, P parked, I started, - not started" type cr
    STRING "state: O operator, J job, F waiting, P parked, I started, - not started"
    .word XT_TYPE, XT_CR
    # s" H BLOCK... S MAIL ERR JOB" type cr
    STRING "H BLOCK... S MAIL ERR JOB"
    .word XT_TYPE, XT_CR
    # symbol HARTN 0 ?do i hart.show loop ;
    .word XT_DOLITERAL, HARTN, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_I, XT_HARTDOTSHOW, XT_DOLOOP, 2b
1:  .word XT_EXIT
END SHOWDOTHARTS
