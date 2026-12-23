\# # SPDX-License-Identifier: GPL-3.0-only
\ harts.f: show.harts, a line for each hart. Built with HARTN > 1:
\ transpiled to core/words/harts.s, included by core/dict_secs.inc after
\ hart.s. The fields are the hart block's (core/config.inc HART_...).
\ $4A is J and $49 is I: amforth-shell lowercases [char] J and [char] I
\ (snag 90).

:~ hart.field \# ( u-hart u-offset -- a-field ) a field of a hart's block
    swap hart@ + ;

:~ hart.running \# ( u-hart -- c-state ) J running a job, F waiting in hart.serve
    symbol HART_JOB hart.field @ if $4A else [char] F then ;

:~ hart.state \# ( u-hart -- c-state ) O P J F I or - , see show.harts
    dup 0= if drop [char] O exit then
    dup symbol HART_PARKED hart.field @ if drop [char] P exit then
    dup symbol HART_FORTH hart.field @ if hart.running exit then
    symbol HART_STARTED hart.field @ if $49 else [char] - then ;

:~ hart.mail \# ( u-hart -- u-cells ) cells waiting in its inbox
    dup symbol HART_IN_TAIL hart.field @
    swap symbol HART_IN_HEAD hart.field @ - ;

:~ hart.job \# ( u-hart -- xt|0 ) the xt it runs; for hart.call the one called
    dup symbol HART_JOB hart.field @
    dup ['] (hart.call) = if drop symbol HART_CALL_XT hart.field @ exit then
    nip ;

:~ hart.show \# ( u-hart -- ) one line of show.harts
    dup . dup hart@ hex.
    dup hart.state emit space
    dup hart.mail 3 u.r space
    dup symbol HART_ERROR hart.field @ .
    dup 0= if drop ." (the operator)" cr exit then
    hart.job ?dup if xt>string type then cr ;

: show.harts \# ( -- ) a line for each hart: state, inbox, last throw, job
    s" state: O operator, J job, F waiting, P parked, I started, - not started" type cr
    s" H BLOCK... S MAIL ERR JOB" type cr
    symbol HARTN 0 ?do i hart.show loop ;
