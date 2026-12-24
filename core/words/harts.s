# transpiling core/src/harts.f on 2026/12/24 07:56:22

# \# # SPDX-License-Identifier: GPL-3.0-only
# harts.f: show.harts, a line for each hart. Built with HARTN > 1:
# transpiled to core/words/harts.s, included by core/dict_secs.inc after
# hart.s. The fields are the hart block's (core/config.inc HART_...).
# $4A is J and $49 is I: amforth-shell lowercases [char] J and [char] I
# (snag 90).
# -hart +hart stop and start a hart as -task +task do a task: it stops at
# its next pause (mtpause), so never inside a lock, in whichever task of
# its ring gets there first. Needs multi: under single pause does nothing.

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
# :~ hart.state \# ( u-hart -- c-state ) O P S J F I or - , see show.harts
# ================================================================================
NOCOLON "hart.state", HARTDOTSTATE /* ( u-hart -- c-state ) O P S J F I or - , see show.harts */
    # dup 0= if drop [char] O exit then
    .word XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_DOLITERAL, 0x4F, XT_FINISH
1:
    # dup symbol HART_PARKED hart.field @ if drop [char] P exit then
    .word XT_DUP, XT_DOLITERAL, HART_PARKED, XT_HARTDOTFIELD, XT_FETCH, XT_DOCONDBRANCH, 2f, XT_DROP, XT_DOLITERAL, 0x50, XT_FINISH
2:
    # dup symbol HART_STOPPED hart.field @ if drop [char] S exit then
    .word XT_DUP, XT_DOLITERAL, HART_STOPPED, XT_HARTDOTFIELD, XT_FETCH, XT_DOCONDBRANCH, 3f, XT_DROP, XT_DOLITERAL, 0x53, XT_FINISH
3:
    # dup symbol HART_FORTH hart.field @ if hart.running exit then
    .word XT_DUP, XT_DOLITERAL, HART_FORTH, XT_HARTDOTFIELD, XT_FETCH, XT_DOCONDBRANCH, 4f, XT_HARTDOTRUNNING, XT_FINISH
4:
    # symbol HART_STARTED hart.field @ if $49 else [char] - then ;
    .word XT_DOLITERAL, HART_STARTED, XT_HARTDOTFIELD, XT_FETCH, XT_DOCONDBRANCH, 5f, XT_DOLITERAL, 0x49, XT_DOBRANCH, 6f
5:  .word XT_DOLITERAL, 0x2D
6:  .word XT_EXIT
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
    # dup hart.mail 4 u.r space
    .word XT_DUP, XT_HARTDOTMAIL, XT_FOUR, XT_UDOTR, XT_SPACE
    # dup symbol HART_ERROR hart.field @ s>d 4 d.r space
    .word XT_DUP, XT_DOLITERAL, HART_ERROR, XT_HARTDOTFIELD, XT_FETCH, XT_S2D, XT_FOUR, XT_DDOTR, XT_SPACE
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
    # s" state: O operator, J job, F waiting, S stopped, P parked," type
    STRING "state: O operator, J job, F waiting, S stopped, P parked,"
    .word XT_TYPE
    # s"  I started, - not started" type cr
    STRING " I started, - not started"
    .word XT_TYPE, XT_CR
    # s" H BLOCK... S MAIL  ERR JOB" type cr
    STRING "H BLOCK... S MAIL  ERR JOB"
    .word XT_TYPE, XT_CR
    # symbol HARTN 0 ?do i hart.show loop ;
    .word XT_DOLITERAL, HARTN, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_I, XT_HARTDOTSHOW, XT_DOLOOP, 2b
1:  .word XT_EXIT
END SHOWDOTHARTS

# -hart and +hart

# ================================================================================
# #1000 constant hart.stop.ms
# ================================================================================
CONSTANT "hart.stop.ms", HARTDOTSTOPDOTMS, 0x3E8
END HARTDOTSTOPDOTMS

# ================================================================================
# :~ hart.other \# ( u-hart -- u-hart ) a hart above 0, or throw
# ================================================================================
NOCOLON "hart.other", HARTDOTOTHER /* ( u-hart -- u-hart ) a hart above 0, or throw */
    # dup 1 symbol HARTN within 0= if symbol EARGN throw then ;
    .word XT_DUP, XT_ONE, XT_DOLITERAL, HARTN, XT_WITHIN, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, EARGN, XT_THROW
1:  .word XT_EXIT
END HARTDOTOTHER

# ================================================================================
# :~ hart.stopped? \# ( u-hart -- f-stopped ) has it stopped at a pause
# ================================================================================
NOCOLON "hart.stopped?", HARTDOTSTOPPEDQ /* ( u-hart -- f-stopped ) has it stopped at a pause */
    # symbol HART_STOPPED hart.field @ 0<> ;
    .word XT_DOLITERAL, HART_STOPPED, XT_HARTDOTFIELD, XT_FETCH, XT_NOTZEROEQUAL, XT_EXIT
END HARTDOTSTOPPEDQ

# ==================================================================================
# :~ hart.wait \# ( u-hart -- f-stopped ) wait, hart.stop.ms at most, for it to stop
# ==================================================================================
NOCOLON "hart.wait", HARTDOTWAIT /* ( u-hart -- f-stopped ) wait, hart.stop.ms at most, for it to stop */
    # hart.stop.ms 0 ?do
    .word XT_HARTDOTSTOPDOTMS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
        # dup hart.stopped? if drop true unloop exit then
        .word XT_DUP, XT_HARTDOTSTOPPEDQ, XT_DOCONDBRANCH, 3f, XT_DROP, XT_TRUE, XT_UNLOOP, XT_FINISH
3:
        # 1 ms
        .word XT_ONE, XT_MS
    # loop
    .word XT_DOLOOP, 2b
1:
    # hart.stopped? ;
    .word XT_HARTDOTSTOPPEDQ, XT_EXIT
END HARTDOTWAIT

# ================================================================================
# : -hart \# ( u-hart -- ) stop hart u at its next pause, as -task; needs multi
# ================================================================================
COLON "-hart", MINUSHART /* ( u-hart -- ) stop hart u at its next pause, as -task; needs multi */
    # hart.other
    .word XT_HARTDOTOTHER
    # ['] pause defer@ ['] nop = if symbol EUNSUP throw then
    .word XT_DOXLITERAL, XT_PAUSE, XT_DEFER_FETCH, XT_DOXLITERAL, XT_NOP, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, EUNSUP, XT_THROW
1:
    # true over symbol HART_STOP hart.field !
    .word XT_TRUE, XT_OVER, XT_DOLITERAL, HART_STOP, XT_HARTDOTFIELD, XT_STORE
    # dup hart.wait if drop exit then
    .word XT_DUP, XT_HARTDOTWAIT, XT_DOCONDBRANCH, 2f, XT_DROP, XT_FINISH
2:
    # false swap symbol HART_STOP hart.field !  \ it never paused: not stopped
    .word XT_FALSE, XT_SWAP, XT_DOLITERAL, HART_STOP, XT_HARTDOTFIELD, XT_STORE
    # symbol EUNSUP throw ;
    .word XT_DOLITERAL, EUNSUP, XT_THROW, XT_EXIT
END MINUSHART

# ================================================================================
# : +hart \# ( u-hart -- ) let hart u go on after -hart, as +task
# ================================================================================
COLON "+hart", PLUSHART /* ( u-hart -- ) let hart u go on after -hart, as +task */
    # hart.other false swap symbol HART_STOP hart.field ! ;
    .word XT_HARTDOTOTHER, XT_FALSE, XT_SWAP, XT_DOLITERAL, HART_STOP, XT_HARTDOTFIELD, XT_STORE, XT_EXIT
END PLUSHART
