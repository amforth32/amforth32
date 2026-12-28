# SPDX-License-Identifier: GPL-3.0-only
# Words on the harts (multi-core.md), built with HARTN > 1. hart# ( -- h ),
# hart.lock? hart.unlock (hart.fence) are per architecture (rv/words/),
# hart.wake ( h -- ) per target.

# : hart@ ( h -- a ) hart_size * HARTS + ;
COLON "hart@", HARTAT /* ( h -- a ) the block of hart h, as task@ for tasks */
    .word XT_DOLITERAL, hart_size, XT_STAR
    .word XT_DOLITERAL, RAM_lower_HARTS, XT_PLUS, XT_EXIT
END HARTAT

# : hart? ( h -- f ) hart@ HART_STARTED + @ ;
COLON "hart?", HARTQ /* ( h -- f ) has hart h started */
    .word XT_HARTAT, XT_DOLITERAL, HART_STARTED, XT_PLUS, XT_FETCH, XT_EXIT
END HARTQ

# : hart.lock ( a-lock -- ) begin dup hart.lock? 0= while pause repeat drop ;
COLON "hart.lock", HARTLOCK /* ( a-lock -- ) take the lock, pausing while busy */
1:  .word XT_DUP, XT_HARTLOCKQ, XT_DOCONDBRANCH, 2f, XT_DROP, XT_EXIT
2:  .word XT_PAUSE, XT_DOBRANCH, 1b
END HARTLOCK

# : hart.mail? ( -- f ) hart# hart@ dup HART_IN_TAIL + @ swap HART_IN_HEAD + @ <> ;
COLON "hart.mail?", HARTMAILQ /* ( -- f-mail ) is anything in my inbox */
    .word XT_HARTNUM, XT_HARTAT, XT_DUP, XT_DOLITERAL, HART_IN_TAIL, XT_PLUS
    .word XT_FETCH, XT_SWAP, XT_DOLITERAL, HART_IN_HEAD, XT_PLUS, XT_FETCH
    .word XT_NOTEQUAL, XT_EXIT
END HARTMAILQ

# The inbox: a ring of HART_IN_SIZE cells in each hart block. Tail counts
# the cells put, head the cells taken; tail - head is the number waiting.
# Senders (any hart, any task) put under HART_IN_LOCK; only the hart
# itself takes, so taking needs no lock. (hart.fence): a slot is written
# before the tail moves past it, and read before the head does.

# : hart.send ( x h -- )
#   dup >r hart@ >r                        \ R: h a
#   begin r@ HART_IN_LOCK + hart.lock
#     r@ HART_IN_TAIL + @ r@ HART_IN_HEAD + @ - HART_IN_SIZE u< 0=
#   while r@ HART_IN_LOCK + hart.unlock pause repeat
#   (hart.fence)
#   r@ HART_IN_TAIL + @ HART_IN_SIZE 1- and cells r@ + HART_IN_SLOTS + !
#   (hart.fence)
#   1 r@ HART_IN_TAIL + +!
#   r> HART_IN_LOCK + hart.unlock
#   r> dup hart# <> if hart.wake else drop then ;
COLON "hart.send", HARTSEND /* ( x h -- ) send x to hart h: waits while full, wakes h */
    .word XT_DUP, XT_TO_R, XT_HARTAT, XT_TO_R
1:  .word XT_R_FETCH, XT_DOLITERAL, HART_IN_LOCK, XT_PLUS, XT_HARTLOCK
    .word XT_R_FETCH, XT_DOLITERAL, HART_IN_TAIL, XT_PLUS, XT_FETCH
    .word XT_R_FETCH, XT_DOLITERAL, HART_IN_HEAD, XT_PLUS, XT_FETCH
    .word XT_MINUS, XT_DOLITERAL, HART_IN_SIZE, XT_ULESS, XT_ZEROEQUAL
    .word XT_DOCONDBRANCH, 2f
    .word XT_R_FETCH, XT_DOLITERAL, HART_IN_LOCK, XT_PLUS, XT_HARTUNLOCK
    .word XT_PAUSE, XT_DOBRANCH, 1b
2:  .word XT_HARTFENCE
    .word XT_R_FETCH, XT_DOLITERAL, HART_IN_TAIL, XT_PLUS, XT_FETCH
    .word XT_DOLITERAL, HART_IN_SIZE - 1, XT_AND, XT_CELLS, XT_R_FETCH, XT_PLUS
    .word XT_DOLITERAL, HART_IN_SLOTS, XT_PLUS, XT_STORE
    .word XT_HARTFENCE
    .word XT_DOLITERAL, 1, XT_R_FETCH, XT_DOLITERAL, HART_IN_TAIL, XT_PLUS
    .word XT_PLUSSTORE
    .word XT_R_FROM, XT_DOLITERAL, HART_IN_LOCK, XT_PLUS, XT_HARTUNLOCK
    .word XT_R_FROM, XT_DUP, XT_HARTNUM, XT_NOTEQUAL, XT_DOCONDBRANCH, 3f
    .word XT_HARTWAKE, XT_EXIT
3:  .word XT_DROP, XT_EXIT
END HARTSEND

# : hart.receive ( -- x )
#   begin hart.mail? 0= while pause hart.doze repeat   \ hart.doze: sleeps if alone
#   (hart.fence)
#   hart# hart@ >r
#   r@ HART_IN_HEAD + @ HART_IN_SIZE 1- and cells r@ + HART_IN_SLOTS + @
#   (hart.fence)
#   1 r> HART_IN_HEAD + +! ;
COLON "hart.receive", HARTRECEIVE /* ( -- x ) next cell from my inbox, waits */
1:  .word XT_HARTMAILQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f
    .word XT_PAUSE, XT_HARTDOZE, XT_DOBRANCH, 1b
2:  .word XT_HARTFENCE
    .word XT_HARTNUM, XT_HARTAT, XT_TO_R
    .word XT_R_FETCH, XT_DOLITERAL, HART_IN_HEAD, XT_PLUS, XT_FETCH
    .word XT_DOLITERAL, HART_IN_SIZE - 1, XT_AND, XT_CELLS, XT_R_FETCH, XT_PLUS
    .word XT_DOLITERAL, HART_IN_SLOTS, XT_PLUS, XT_FETCH
    .word XT_HARTFENCE
    .word XT_DOLITERAL, 1, XT_R_FROM, XT_DOLITERAL, HART_IN_HEAD, XT_PLUS
    .word XT_PLUSSTORE, XT_EXIT
END HARTRECEIVE

# Flash lockout (multi-core.md stage 7): only hart 0 writes flash; while
# it does, the other started harts wait in hart_park, in RAM.

# : hart.park ( -- )
#   hart# if EUNSUP throw then
#   HARTN 1 ?do i hart? if -1 i hart@ HART_PARK + !  i hart.wake then loop
#   HARTN 1 ?do i hart? if
#     hart.park.ms                        \ ms left for this hart; 0: no limit
#     begin i hart@ HART_PARKED + @ 0= while
#       dup if 1- dup 0= if hart.unpark EPARK throw then  1 ms  else pause then
#     repeat drop
#   then loop ;
# A hart running Forth receives the message to park as an interrupt: while
# its interrupts are off the message waits, and so does hart.park. On a
# hart above 0 keep interrupts-off sections short, and never wait for
# hart 0 in one (hart.park would wait for ever; with hart.park.ms above 0
# it lets every hart go again and throws EPARK).
VALUE "hart.park.ms", HARTDOTPARKDOTMS, 0 /* ( -- u ) hart.park's limit a hart, ms; 0: none */
COLON "hart.park", HARTPARK /* ( -- ) park the other harts, for a flash write */
    .word XT_HARTNUM, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, EUNSUP, XT_THROW
1:  .word XT_DOLITERAL, HARTN, XT_ONE, XT_DODO
2:  .word XT_I, XT_HARTQ, XT_DOCONDBRANCH, 3f
    .word XT_TRUE, XT_I, XT_HARTAT, XT_DOLITERAL, HART_PARK, XT_PLUS, XT_STORE
    .word XT_I, XT_HARTWAKE
3:  .word XT_DOLOOP, 2b
    .word XT_DOLITERAL, HARTN, XT_ONE, XT_DODO
4:  .word XT_I, XT_HARTQ, XT_DOCONDBRANCH, 6f
    .word XT_HARTDOTPARKDOTMS
5:  .word XT_I, XT_HARTAT, XT_DOLITERAL, HART_PARKED, XT_PLUS, XT_FETCH
    .word XT_ZEROEQUAL, XT_DOCONDBRANCH, 8f
    .word XT_DUP, XT_DOCONDBRANCH, 7f
    .word XT_1MINUS, XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 9f
    .word XT_HARTUNPARK, XT_DOLITERAL, EPARK, XT_THROW
9:  .word XT_ONE, XT_MS, XT_DOBRANCH, 5b
7:  .word XT_PAUSE, XT_DOBRANCH, 5b
8:  .word XT_DROP
6:  .word XT_DOLOOP, 4b
    .word XT_EXIT
END HARTPARK

# : hart.unpark ( -- )
#   HARTN 1 ?do 0 i hart@ HART_PARK + ! loop
#   HARTN 1 ?do
#     begin i hart@ HART_PARKED + @ while pause repeat
#   loop ;
COLON "hart.unpark", HARTUNPARK /* ( -- ) let the parked harts go on */
    .word XT_DOLITERAL, HARTN, XT_ONE, XT_DODO
1:  .word XT_ZERO, XT_I, XT_HARTAT, XT_DOLITERAL, HART_PARK, XT_PLUS, XT_STORE
    .word XT_DOLOOP, 1b
    .word XT_DOLITERAL, HARTN, XT_ONE, XT_DODO
2:  .word XT_I, XT_HARTAT, XT_DOLITERAL, HART_PARKED, XT_PLUS, XT_FETCH
    .word XT_DOCONDBRANCH, 3f, XT_PAUSE, XT_DOBRANCH, 2b
3:  .word XT_DOLOOP, 2b
    .word XT_EXIT
END HARTUNPARK

# Forth on the harts above 0 (multi-core.md stage 5): hart.start makes
# hart_idle run hart_forth (rv/hart.s), then hart.warm, then hart.serve.

# : hart.serve ( -- )
#   begin
#     begin depth while drop repeat          \ jobs are ( -- )
#     hart.receive dup hart# hart@ HART_JOB + !   \ show.harts shows it
#     catch  0 hart# hart@ HART_JOB + !
#     ?dup if hart# hart@ HART_ERROR + ! then
#   again ;
COLON "hart.serve", HARTSERVE /* ( -- ) run each xt from my inbox; a throw kept */
1:  .word XT_DEPTH, XT_DOCONDBRANCH, 2f, XT_DROP, XT_DOBRANCH, 1b
2:  .word XT_HARTRECEIVE
    .word XT_DUP, XT_HARTNUM, XT_HARTAT, XT_DOLITERAL, HART_JOB, XT_PLUS, XT_STORE
    .word XT_CATCH
    .word XT_ZERO, XT_HARTNUM, XT_HARTAT, XT_DOLITERAL, HART_JOB, XT_PLUS, XT_STORE
    .word XT_QDUP, XT_DOCONDBRANCH, 1b
    .word XT_HARTNUM, XT_HARTAT, XT_DOLITERAL, HART_ERROR, XT_PLUS, XT_STORE
    .word XT_DOBRANCH, 1b
END HARTSERVE

# : hart.start ( h -- )
#   TASKNH 0= if EUNSUP throw then
#   dup 1 HARTN within 0= if EARGN throw then
#   dup hart@ HART_FORTH + @ if ETACTV throw then
#   hart_forth over hart@ HART_RUN + !  dup hart.wake   \ hart_idle sleeps
#   hart.stop.ms 0 ?do                    \ till it runs Forth (snag 107)
#       dup hart@ HART_FORTH + @ if drop unloop exit then
#       1 ms
#   loop
#   drop EUNSUP throw ;                   \ it never came up
# Returns once the hart runs Forth, so +task or hart.call on it may follow
# at once; a hart that is not there (QEMU without its -smp) throws.
COLON "hart.start", HARTSTART /* ( h -- ) hart h runs Forth: hart.serve, on return */
.if TASKNH == 0
    .word XT_DOLITERAL, EUNSUP, XT_THROW
.endif
    .word XT_DUP, XT_ONE, XT_DOLITERAL, HARTN, XT_WITHIN, XT_ZEROEQUAL
    .word XT_DOCONDBRANCH, 1f, XT_DOLITERAL, EARGN, XT_THROW
1:  .word XT_DUP, XT_HARTAT, XT_DOLITERAL, HART_FORTH, XT_PLUS, XT_FETCH
    .word XT_DOCONDBRANCH, 2f, XT_DOLITERAL, ETACTV, XT_THROW
2:  .word XT_DOLITERAL, hart_forth, XT_OVER, XT_HARTAT
    .word XT_DOLITERAL, HART_RUN, XT_PLUS, XT_STORE, XT_DUP, XT_HARTWAKE
    .word XT_HARTDOTSTOPDOTMS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
4:  .word XT_DUP, XT_HARTAT, XT_DOLITERAL, HART_FORTH, XT_PLUS, XT_FETCH
    .word XT_DOCONDBRANCH, 5f, XT_DROP, XT_UNLOOP, XT_FINISH
5:  .word XT_ONE, XT_MS, XT_DOLOOP, 4b
3:  .word XT_DROP, XT_DOLITERAL, EUNSUP, XT_THROW
END HARTSTART

# The call (multi-core.md stage 6): run an xt on another hart and wait.
# One call slot per hart block; its lock keeps one call at a time. The
# fence before HART_CALL_DONE makes all the job wrote visible to the
# caller once hart.call returns.

# : (hart.call) ( -- )
#   hart# hart@ >r
#   r@ HART_CALL_XT + @ catch r@ HART_CALL_ERROR + !
#   (hart.fence) -1 r> HART_CALL_DONE + ! ;
COLON "(hart.call)", PHARTCALL /* ( -- ) on the called hart: run the call slot's xt */
    .word XT_HARTNUM, XT_HARTAT, XT_TO_R
    .word XT_R_FETCH, XT_DOLITERAL, HART_CALL_XT, XT_PLUS, XT_FETCH, XT_CATCH
    .word XT_R_FETCH, XT_DOLITERAL, HART_CALL_ERROR, XT_PLUS, XT_STORE
    .word XT_HARTFENCE, XT_TRUE, XT_R_FROM, XT_DOLITERAL, HART_CALL_DONE, XT_PLUS
    .word XT_STORE, XT_EXIT
END PHARTCALL

# : hart.call ( xt h -- )
#   dup HARTN u< 0= if EARGN throw then
#   dup hart# = if EARGN throw then
#   dup hart@ HART_FORTH + @ 0= if EUNSUP throw then
#   dup >r hart@ >r                                \ R: h a
#   r@ HART_CALL_LOCK + hart.lock
#   r@ HART_CALL_XT + !  0 r@ HART_CALL_ERROR + !  0 r@ HART_CALL_DONE + !
#   ['] (hart.call) r> r@ swap >r hart.send
#   begin r@ HART_CALL_DONE + @ 0= while pause repeat
#   (hart.fence) r@ HART_CALL_ERROR + @
#   r> HART_CALL_LOCK + hart.unlock rdrop
#   ?dup if throw then ;
COLON "hart.call", HARTCALL /* ( xt h -- ) run xt on hart h and wait; its throw here */
    .word XT_DUP, XT_DOLITERAL, HARTN, XT_ULESS, XT_ZEROEQUAL
    .word XT_DOCONDBRANCH, 1f, XT_DOLITERAL, EARGN, XT_THROW
1:  .word XT_DUP, XT_HARTNUM, XT_EQUAL
    .word XT_DOCONDBRANCH, 2f, XT_DOLITERAL, EARGN, XT_THROW
2:  .word XT_DUP, XT_HARTAT, XT_DOLITERAL, HART_FORTH, XT_PLUS, XT_FETCH
    .word XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_DOLITERAL, EUNSUP, XT_THROW
3:  .word XT_DUP, XT_TO_R, XT_HARTAT, XT_TO_R
    .word XT_R_FETCH, XT_DOLITERAL, HART_CALL_LOCK, XT_PLUS, XT_HARTLOCK
    .word XT_R_FETCH, XT_DOLITERAL, HART_CALL_XT, XT_PLUS, XT_STORE
    .word XT_ZERO, XT_R_FETCH, XT_DOLITERAL, HART_CALL_ERROR, XT_PLUS, XT_STORE
    .word XT_ZERO, XT_R_FETCH, XT_DOLITERAL, HART_CALL_DONE, XT_PLUS, XT_STORE
    .word XT_DOXLITERAL, XT_PHARTCALL, XT_R_FROM, XT_R_FETCH, XT_SWAP, XT_TO_R
    .word XT_HARTSEND
4:  .word XT_R_FETCH, XT_DOLITERAL, HART_CALL_DONE, XT_PLUS, XT_FETCH
    .word XT_ZEROEQUAL, XT_DOCONDBRANCH, 5f, XT_PAUSE, XT_DOBRANCH, 4b
5:  .word XT_HARTFENCE
    .word XT_R_FETCH, XT_DOLITERAL, HART_CALL_ERROR, XT_PLUS, XT_FETCH
    .word XT_R_FROM, XT_DOLITERAL, HART_CALL_LOCK, XT_PLUS, XT_HARTUNLOCK, XT_RDROP
    .word XT_QDUP, XT_DOCONDBRANCH, 6f, XT_THROW
6:  .word XT_EXIT
END HARTCALL
