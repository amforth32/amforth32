# transpiling core/src/hart.tpf on 2026/12/28 22:24:57

# SPDX-License-Identifier: GPL-3.0-only
# hart.tpf: the words on the harts (multi-core.md): the hart blocks, the
# inbox, the flash lockout, Forth on the harts above 0, the call. Built with
# HARTN > 1: transpiled to core/words/hart.s, included by core/dict_secs.inc
# before harts.s (core/src/harts.f). Transpile it on a HARTN > 1 image
# (rv/mcu/qemu or arm/mcu/qemu make multi), with empty RAM (snag 84); it is
# not in TPF (make transpile), which runs on the one-hart default image.
# The fields are the hart block's (core/config.inc HART_...).
# Machine code, per architecture: hart# hart.lock? hart.unlock (hart.fence)
# hart.doze (rv/words/, arm/words/); hart.wake per target. hart.warm is
# rv/src/hart-warm.tpf and arm/src/hart-warm.tpf. hart.start uses
# hart.stop.ms from harts.f, already in the image when this transpiles.
# Lifted from the Forth comments of the hand-written hart.s (28 Dec 2026)
# as they stood, so the transpile could be compared with the hand code word
# for word (multi-core.md, 28 Dec 2026); since then only hart.unpark.wait
# and hart.serve.clear are factored out (snag 122), and hart.park.wait
# (which also fixed hart.park.ms waiting one ms short). hart.call's r> r@
# swap >r breaks rule 12 of common/coding.md: factoring it is a later step.

# ================================================================================
# : hart@ \# ( u-hart -- a-block ) the block of hart u, as task@ for tasks
# ================================================================================
COLON "hart@", HARTAT /* ( u-hart -- a-block ) the block of hart u, as task@ for tasks */
    # symbol hart_size * symbol RAM_lower_HARTS + ;
    .word XT_DOLITERAL, hart_size, XT_STAR, XT_DOLITERAL, RAM_lower_HARTS, XT_PLUS, XT_EXIT
END HARTAT

# ================================================================================
# : hart? \# ( u-hart -- f-started ) has hart u started
# ================================================================================
COLON "hart?", HARTQ /* ( u-hart -- f-started ) has hart u started */
    # hart@ symbol HART_STARTED + @ ;
    .word XT_HARTAT, XT_DOLITERAL, HART_STARTED, XT_PLUS, XT_FETCH, XT_EXIT
END HARTQ

# ================================================================================
# : hart.lock \# ( a-lock -- ) take the lock, pausing while busy
# ================================================================================
COLON "hart.lock", HARTDOTLOCK /* ( a-lock -- ) take the lock, pausing while busy */
    # begin
1:      # dup hart.lock? 0=
        .word XT_DUP, XT_HARTLOCKQ, XT_ZEROEQUAL
    # while
    .word XT_DOCONDBRANCH, 2f
        # pause
        .word XT_PAUSE
    # repeat
    .word XT_DOBRANCH, 1b
2:
    # drop ;
    .word XT_DROP, XT_EXIT
END HARTDOTLOCK

# The inbox: a ring of HART_IN_SIZE cells in each hart block. Tail counts
# the cells put, head the cells taken; tail - head is the number waiting.
# Senders (any hart, any task) put under HART_IN_LOCK; only the hart
# itself takes, so taking needs no lock. (hart.fence): a slot is written
# before the tail moves past it, and read before the head does.
# HART_IN_SIZE is a power of 2: HART_IN_SIZE-1 masks a count to a slot (an
# assembler expression, one literal).

# ================================================================================
# : hart.mail? \# ( -- f-mail ) is anything in my inbox
# ================================================================================
COLON "hart.mail?", HARTDOTMAILQ /* ( -- f-mail ) is anything in my inbox */
    # hart# hart@
    .word XT_HARTNUM, XT_HARTAT
    # dup symbol HART_IN_TAIL + @
    .word XT_DUP, XT_DOLITERAL, HART_IN_TAIL, XT_PLUS, XT_FETCH
    # swap symbol HART_IN_HEAD + @ <> ;
    .word XT_SWAP, XT_DOLITERAL, HART_IN_HEAD, XT_PLUS, XT_FETCH, XT_NOTEQUAL, XT_EXIT
END HARTDOTMAILQ

# ================================================================================
# : hart.send \# ( x-cell u-hart -- ) send x to hart u: waits while full, wakes it
# ================================================================================
COLON "hart.send", HARTDOTSEND /* ( x-cell u-hart -- ) send x to hart u: waits while full, wakes it */
    # dup >r hart@ >r \ ( R: u-hart a-block )
    .word XT_DUP, XT_TO_R, XT_HARTAT, XT_TO_R
    # begin
1:      # r@ symbol HART_IN_LOCK + hart.lock
        .word XT_R_FETCH, XT_DOLITERAL, HART_IN_LOCK, XT_PLUS, XT_HARTDOTLOCK
        # r@ symbol HART_IN_TAIL + @ r@ symbol HART_IN_HEAD + @ -
        .word XT_R_FETCH, XT_DOLITERAL, HART_IN_TAIL, XT_PLUS, XT_FETCH, XT_R_FETCH, XT_DOLITERAL, HART_IN_HEAD, XT_PLUS, XT_FETCH, XT_MINUS
        # symbol HART_IN_SIZE u< 0=
        .word XT_DOLITERAL, HART_IN_SIZE, XT_ULESS, XT_ZEROEQUAL
    # while
    .word XT_DOCONDBRANCH, 2f
        # r@ symbol HART_IN_LOCK + hart.unlock
        .word XT_R_FETCH, XT_DOLITERAL, HART_IN_LOCK, XT_PLUS, XT_HARTUNLOCK
        # pause
        .word XT_PAUSE
    # repeat
    .word XT_DOBRANCH, 1b
2:
    # (hart.fence)
    .word XT_HARTFENCE
    # r@ symbol HART_IN_TAIL + @ symbol HART_IN_SIZE-1 and cells
    .word XT_R_FETCH, XT_DOLITERAL, HART_IN_TAIL, XT_PLUS, XT_FETCH, XT_DOLITERAL, HART_IN_SIZE-1, XT_AND, XT_CELLS
    # r@ + symbol HART_IN_SLOTS + !
    .word XT_R_FETCH, XT_PLUS, XT_DOLITERAL, HART_IN_SLOTS, XT_PLUS, XT_STORE
    # (hart.fence)
    .word XT_HARTFENCE
    # 1 r@ symbol HART_IN_TAIL + +!
    .word XT_ONE, XT_R_FETCH, XT_DOLITERAL, HART_IN_TAIL, XT_PLUS, XT_PLUSSTORE
    # r> symbol HART_IN_LOCK + hart.unlock
    .word XT_R_FROM, XT_DOLITERAL, HART_IN_LOCK, XT_PLUS, XT_HARTUNLOCK
    # r> dup hart# <> if hart.wake else drop then ;
    .word XT_R_FROM, XT_DUP, XT_HARTNUM, XT_NOTEQUAL, XT_DOCONDBRANCH, 3f, XT_HARTWAKE, XT_DOBRANCH, 4f
3:  .word XT_DROP
4:  .word XT_EXIT
END HARTDOTSEND

# ================================================================================
# : hart.receive \# ( -- x-cell ) next cell from my inbox, waits
# ================================================================================
COLON "hart.receive", HARTDOTRECEIVE /* ( -- x-cell ) next cell from my inbox, waits */
/*
   hart.doze sleeps only if its task is alone in its ring
*/
    # begin
1:      # hart.mail? 0=
        .word XT_HARTDOTMAILQ, XT_ZEROEQUAL
    # while
    .word XT_DOCONDBRANCH, 2f
        # pause hart.doze
        .word XT_PAUSE, XT_HARTDOZE
    # repeat
    .word XT_DOBRANCH, 1b
2:
    # (hart.fence)
    .word XT_HARTFENCE
    # hart# hart@ >r
    .word XT_HARTNUM, XT_HARTAT, XT_TO_R
    # r@ symbol HART_IN_HEAD + @ symbol HART_IN_SIZE-1 and cells
    .word XT_R_FETCH, XT_DOLITERAL, HART_IN_HEAD, XT_PLUS, XT_FETCH, XT_DOLITERAL, HART_IN_SIZE-1, XT_AND, XT_CELLS
    # r@ + symbol HART_IN_SLOTS + @
    .word XT_R_FETCH, XT_PLUS, XT_DOLITERAL, HART_IN_SLOTS, XT_PLUS, XT_FETCH
    # (hart.fence)
    .word XT_HARTFENCE
    # 1 r> symbol HART_IN_HEAD + +! ;
    .word XT_ONE, XT_R_FROM, XT_DOLITERAL, HART_IN_HEAD, XT_PLUS, XT_PLUSSTORE, XT_EXIT
END HARTDOTRECEIVE

# Flash lockout (multi-core.md stage 7): only hart 0 writes flash; while
# it does, the other started harts wait in hart_park, in RAM.
# A hart running Forth receives the message to park as an interrupt: while
# its interrupts are off the message waits, and so does hart.park. On a
# hart above 0 keep interrupts-off sections short, and never wait for
# hart 0 in one (hart.park would wait for ever; with hart.park.ms above 0
# it lets every hart go again and throws EPARK).

# ================================================================================
# 0 value hart.park.ms \# ( -- u-ms ) hart.park's limit a hart, ms; 0: none
# ================================================================================
VALUE "hart.park.ms", HARTDOTPARKDOTMS, 0x0 /* ( -- u-ms ) hart.park's limit a hart, ms; 0: none */
END HARTDOTPARKDOTMS

# ===================================================================================
# :~ hart.park.wait \# ( u-hart -- ) wait till hart u is parked, hart.park.ms at most
# ===================================================================================
NOCOLON "hart.park.wait", HARTDOTPARKDOTWAIT /* ( u-hart -- ) wait till hart u is parked, hart.park.ms at most */
/*
   one hart: wait till it is parked; with hart.park.ms above 0, at most that
   many ms (1 ms a turn), then a last look: not parked, every hart goes on
   again and EPARK is thrown. A word of its own (snag 122: a ?do body that
   starts with begin hangs the transpiler).
*/
    # hart.park.ms swap \ ( u-ms u-hart ) ms left; 0: no limit
    .word XT_HARTDOTPARKDOTMS, XT_SWAP
    # begin
1:      # dup hart@ symbol HART_PARKED + @ 0=
        .word XT_DUP, XT_HARTAT, XT_DOLITERAL, HART_PARKED, XT_PLUS, XT_FETCH, XT_ZEROEQUAL
    # while
    .word XT_DOCONDBRANCH, 2f
        # over if
        .word XT_OVER, XT_DOCONDBRANCH, 3f
            # 1 ms  swap 1- swap
            .word XT_ONE, XT_MS, XT_SWAP, XT_1MINUS, XT_SWAP
            # over 0= if
            .word XT_OVER, XT_ZEROEQUAL, XT_DOCONDBRANCH, 4f
                # dup hart@ symbol HART_PARKED + @ 0= if
                .word XT_DUP, XT_HARTAT, XT_DOLITERAL, HART_PARKED, XT_PLUS, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 4f
                    # drop drop hart.unpark symbol EPARK throw
                    .word XT_DROP, XT_DROP, XT_HARTDOTUNPARK, XT_DOLITERAL, EPARK, XT_THROW
                # then
4:          # then
        # else
        .word XT_DOBRANCH, 5f
3:
            # pause
            .word XT_PAUSE
        # then
5:  # repeat
    .word XT_DOBRANCH, 1b
2:
    # drop drop ;
    .word XT_DROP, XT_DROP, XT_EXIT
END HARTDOTPARKDOTWAIT

# ================================================================================
# :~ hart.unpark.wait \# ( u-hart -- ) wait till hart u has left hart_park
# ================================================================================
NOCOLON "hart.unpark.wait", HARTDOTUNPARKDOTWAIT /* ( u-hart -- ) wait till hart u has left hart_park */
/*
   snag 122: a ?do body that starts with begin hangs the transpiler, so
   the wait is a word of its own
*/
    # begin
1:      # dup hart@ symbol HART_PARKED + @
        .word XT_DUP, XT_HARTAT, XT_DOLITERAL, HART_PARKED, XT_PLUS, XT_FETCH
    # while
    .word XT_DOCONDBRANCH, 2f
        # pause
        .word XT_PAUSE
    # repeat
    .word XT_DOBRANCH, 1b
2:
    # drop ;
    .word XT_DROP, XT_EXIT
END HARTDOTUNPARKDOTWAIT

# ================================================================================
# : hart.unpark \# ( -- ) let the parked harts go on
# ================================================================================
COLON "hart.unpark", HARTDOTUNPARK /* ( -- ) let the parked harts go on */
    # symbol HARTN 1 ?do 0 i hart@ symbol HART_PARK + ! loop
    .word XT_DOLITERAL, HARTN, XT_ONE, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_ZERO, XT_I, XT_HARTAT, XT_DOLITERAL, HART_PARK, XT_PLUS, XT_STORE, XT_DOLOOP, 2b
1:
    # symbol HARTN 1 ?do i hart.unpark.wait loop ;
    .word XT_DOLITERAL, HARTN, XT_ONE, XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
4:  .word XT_I, XT_HARTDOTUNPARKDOTWAIT, XT_DOLOOP, 4b
3:  .word XT_EXIT
END HARTDOTUNPARK

# ================================================================================
# : hart.park \# ( -- ) park the other harts, for a flash write
# ================================================================================
COLON "hart.park", HARTDOTPARK /* ( -- ) park the other harts, for a flash write */
    # hart# if symbol EUNSUP throw then
    .word XT_HARTNUM, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, EUNSUP, XT_THROW
1:
    # symbol HARTN 1 ?do
    .word XT_DOLITERAL, HARTN, XT_ONE, XT_QDOCHECK, XT_DOCONDBRANCH, 2f, XT_DODO
3:
        # i hart? if true i hart@ symbol HART_PARK + ! i hart.wake then
        .word XT_I, XT_HARTQ, XT_DOCONDBRANCH, 4f, XT_TRUE, XT_I, XT_HARTAT, XT_DOLITERAL, HART_PARK, XT_PLUS, XT_STORE, XT_I, XT_HARTWAKE
4:
    # loop
    .word XT_DOLOOP, 3b
2:
    # symbol HARTN 1 ?do
    .word XT_DOLITERAL, HARTN, XT_ONE, XT_QDOCHECK, XT_DOCONDBRANCH, 5f, XT_DODO
6:
        # i hart? if i hart.park.wait then
        .word XT_I, XT_HARTQ, XT_DOCONDBRANCH, 7f, XT_I, XT_HARTDOTPARKDOTWAIT
7:
    # loop ;
    .word XT_DOLOOP, 6b
5:  .word XT_EXIT
END HARTDOTPARK

# Forth on the harts above 0 (multi-core.md stage 5): hart.start makes
# hart_idle run hart_forth (rv/hart.s, arm/hart.s), then hart.warm, then
# hart.serve. Jobs are ( -- ): whatever one leaves is dropped.

# ================================================================================
# :~ hart.serve.clear \# ( i*x -- ) drop what the last job left
# ================================================================================
NOCOLON "hart.serve.clear", HARTDOTSERVEDOTCLEAR /* ( i*x -- ) drop what the last job left */
/*
   snag 122: begin begin hangs the transpiler, so the clearing loop is a
   word of its own
*/
    # begin depth while drop repeat ;
1:  .word XT_DEPTH, XT_DOCONDBRANCH, 2f, XT_DROP, XT_DOBRANCH, 1b
2:  .word XT_EXIT
END HARTDOTSERVEDOTCLEAR

# ================================================================================
# : hart.serve \# ( -- ) run each xt from my inbox; a throw kept
# ================================================================================
COLON "hart.serve", HARTDOTSERVE /* ( -- ) run each xt from my inbox; a throw kept */
    # begin
1:      # hart.serve.clear
        .word XT_HARTDOTSERVEDOTCLEAR
        # hart.receive dup hart# hart@ symbol HART_JOB + ! \ show.tasks shows it
        .word XT_HARTDOTRECEIVE, XT_DUP, XT_HARTNUM, XT_HARTAT, XT_DOLITERAL, HART_JOB, XT_PLUS, XT_STORE
        # catch 0 hart# hart@ symbol HART_JOB + !
        .word XT_CATCH, XT_ZERO, XT_HARTNUM, XT_HARTAT, XT_DOLITERAL, HART_JOB, XT_PLUS, XT_STORE
        # ?dup if hart# hart@ symbol HART_ERROR + ! then
        .word XT_QDUP, XT_DOCONDBRANCH, 2f, XT_HARTNUM, XT_HARTAT, XT_DOLITERAL, HART_ERROR, XT_PLUS, XT_STORE
2:
    # again ;
    .word XT_DOBRANCH, 1b, XT_EXIT
END HARTDOTSERVE

# ================================================================================
# : hart.start \# ( u-hart -- ) hart u runs Forth: hart.serve, on return
# ================================================================================
COLON "hart.start", HARTDOTSTART /* ( u-hart -- ) hart u runs Forth: hart.serve, on return */
/*
   Returns once the hart runs Forth, so +task or hart.call on it may follow
   at once; a hart that is not there (QEMU without its -smp) throws. With
   no task blocks above hart 0 (TASKNH 0) a hart has no task to run Forth.
*/
.if TASKNH == 0
    # symbol EUNSUP throw
    .word XT_DOLITERAL, EUNSUP, XT_THROW
.endif
    # dup 1 symbol HARTN within 0= if symbol EARGN throw then
    .word XT_DUP, XT_ONE, XT_DOLITERAL, HARTN, XT_WITHIN, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, EARGN, XT_THROW
1:
    # dup hart@ symbol HART_FORTH + @ if symbol ETACTV throw then
    .word XT_DUP, XT_HARTAT, XT_DOLITERAL, HART_FORTH, XT_PLUS, XT_FETCH, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, ETACTV, XT_THROW
2:
    # symbol hart_forth over hart@ symbol HART_RUN + !
    .word XT_DOLITERAL, hart_forth, XT_OVER, XT_HARTAT, XT_DOLITERAL, HART_RUN, XT_PLUS, XT_STORE
    # dup hart.wake \ hart_idle sleeps
    .word XT_DUP, XT_HARTWAKE
    # hart.stop.ms 0 ?do \ till it runs Forth (snag 107)
    .word XT_HARTDOTSTOPDOTMS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
4:
        # dup hart@ symbol HART_FORTH + @ if drop unloop exit then
        .word XT_DUP, XT_HARTAT, XT_DOLITERAL, HART_FORTH, XT_PLUS, XT_FETCH, XT_DOCONDBRANCH, 5f, XT_DROP, XT_UNLOOP, XT_FINISH
5:
        # 1 ms
        .word XT_ONE, XT_MS
    # loop
    .word XT_DOLOOP, 4b
3:
    # drop symbol EUNSUP throw ; \ it never came up
    .word XT_DROP, XT_DOLITERAL, EUNSUP, XT_THROW, XT_EXIT
END HARTDOTSTART

# The call (multi-core.md stage 6): run an xt on another hart and wait.
# One call slot per hart block; its lock keeps one call at a time. The
# fence before HART_CALL_DONE makes all the job wrote visible to the
# caller once hart.call returns.

# ================================================================================
# : (hart.call) \# ( -- ) on the called hart: run the call slot's xt
# ================================================================================
COLON "(hart.call)", LPARENHARTDOTCALLRPAREN /* ( -- ) on the called hart: run the call slot's xt */
    # hart# hart@ >r
    .word XT_HARTNUM, XT_HARTAT, XT_TO_R
    # r@ symbol HART_CALL_XT + @ catch r@ symbol HART_CALL_ERROR + !
    .word XT_R_FETCH, XT_DOLITERAL, HART_CALL_XT, XT_PLUS, XT_FETCH, XT_CATCH, XT_R_FETCH, XT_DOLITERAL, HART_CALL_ERROR, XT_PLUS, XT_STORE
    # (hart.fence) true r> symbol HART_CALL_DONE + ! ;
    .word XT_HARTFENCE, XT_TRUE, XT_R_FROM, XT_DOLITERAL, HART_CALL_DONE, XT_PLUS, XT_STORE, XT_EXIT
END LPARENHARTDOTCALLRPAREN

# ================================================================================
# : hart.call \# ( xt-job u-hart -- ) run xt on hart u and wait; its throw here
# ================================================================================
COLON "hart.call", HARTDOTCALL /* ( xt-job u-hart -- ) run xt on hart u and wait; its throw here */
    # dup symbol HARTN u< 0= if symbol EARGN throw then
    .word XT_DUP, XT_DOLITERAL, HARTN, XT_ULESS, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, EARGN, XT_THROW
1:
    # dup hart# = if symbol EARGN throw then
    .word XT_DUP, XT_HARTNUM, XT_EQUAL, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, EARGN, XT_THROW
2:
    # dup hart@ symbol HART_FORTH + @ 0= if symbol EUNSUP throw then
    .word XT_DUP, XT_HARTAT, XT_DOLITERAL, HART_FORTH, XT_PLUS, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_DOLITERAL, EUNSUP, XT_THROW
3:
    # dup >r hart@ >r \ ( R: u-hart a-block )
    .word XT_DUP, XT_TO_R, XT_HARTAT, XT_TO_R
    # r@ symbol HART_CALL_LOCK + hart.lock
    .word XT_R_FETCH, XT_DOLITERAL, HART_CALL_LOCK, XT_PLUS, XT_HARTDOTLOCK
    # r@ symbol HART_CALL_XT + !
    .word XT_R_FETCH, XT_DOLITERAL, HART_CALL_XT, XT_PLUS, XT_STORE
    # 0 r@ symbol HART_CALL_ERROR + !
    .word XT_ZERO, XT_R_FETCH, XT_DOLITERAL, HART_CALL_ERROR, XT_PLUS, XT_STORE
    # 0 r@ symbol HART_CALL_DONE + !
    .word XT_ZERO, XT_R_FETCH, XT_DOLITERAL, HART_CALL_DONE, XT_PLUS, XT_STORE
    # ['] (hart.call) r> r@ swap >r hart.send
    .word XT_DOXLITERAL, XT_LPARENHARTDOTCALLRPAREN, XT_R_FROM, XT_R_FETCH, XT_SWAP, XT_TO_R, XT_HARTDOTSEND
    # begin
4:      # r@ symbol HART_CALL_DONE + @ 0=
        .word XT_R_FETCH, XT_DOLITERAL, HART_CALL_DONE, XT_PLUS, XT_FETCH, XT_ZEROEQUAL
    # while
    .word XT_DOCONDBRANCH, 5f
        # pause
        .word XT_PAUSE
    # repeat
    .word XT_DOBRANCH, 4b
5:
    # (hart.fence) r@ symbol HART_CALL_ERROR + @
    .word XT_HARTFENCE, XT_R_FETCH, XT_DOLITERAL, HART_CALL_ERROR, XT_PLUS, XT_FETCH
    # r> symbol HART_CALL_LOCK + hart.unlock rdrop
    .word XT_R_FROM, XT_DOLITERAL, HART_CALL_LOCK, XT_PLUS, XT_HARTUNLOCK, XT_RDROP
    # ?dup if throw then ;
    .word XT_QDUP, XT_DOCONDBRANCH, 6f, XT_THROW
6:  .word XT_EXIT
END HARTDOTCALL
