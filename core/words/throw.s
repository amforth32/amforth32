# transpiling core/src/throw.f on 2026/12/29 23:19:33

# SPDX-License-Identifier: GPL-3.0-only

# ===================================================================================
# : throw \# ( k*x n -- k*x | i*x n ) if n !=0 jump to just after corresponding CATCH
# ===================================================================================
COLON "throw", THROW /* ( k*x n -- k*x | i*x n ) if n !=0 jump to just after corresponding CATCH */
/*
   THROW restores the stack state to what it was when catch started executing.
   The DS will have the same depth but the contents will have been modified
   by the XT executed by CATCH. THROW pushes n on top of the restored DS.
*/
    # ?dup if             ( n )   \ 0 THROW is no-op
    .word XT_QDUP, XT_DOCONDBRANCH, 1f
.if WANT_DEBUGGER == YES
        # in-isr? @ 0= if
        .word XT_IN_ISRQ, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f
            # (debug-off)         \ suspend stepping during unwind
            .word XT_DEBUG_OFF
        # then
2:
.endif
.if WANT_THROWTXT == YES
        # in-isr? @ 0= if
        .word XT_IN_ISRQ, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f
            # task.save           \ save task state to UA
            .word XT_TASK_SAVE
        # then
3:
.endif
        # handler @ ?dup if   \ handled throw
        .word XT_HANDLER, XT_FETCH, XT_QDUP, XT_DOCONDBRANCH, 4f
            # rp!             ( n )   \ restore RSP to return to
            .word XT_RP_STORE
            # r> handler !    ( n )   \ restore previous HANDLER
            .word XT_R_FROM, XT_HANDLER, XT_STORE
            # r> swap >r      ( dsp ) \ swap previous DSP with n
            .word XT_R_FROM, XT_SWAP, XT_TO_R
            # sp!             ( xt )  \ DS restored, now the executed xp is on top
            .word XT_SP_STORE
            # drop            ( )     \ drop the xp
            .word XT_DROP
            # r>              ( n )   \ restore the exception number
            .word XT_R_FROM
# Return to the caller of CATCH because RS is restored
# to the state that existed when CATCH began execution
.if WANT_DEBUGGER == YES
            # in-isr? @ 0= if
            .word XT_IN_ISRQ, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 5f
                # handler @ if
                .word XT_HANDLER, XT_FETCH, XT_DOCONDBRANCH, 6f
                    # (exit-debug) \ caught by user catch: restore DEBUG and exit to caller
                    .word XT_EXIT_DEBUG
                # then
6:              # 0 debug.next !   \ uncaught (unwound to quit): stop stepping
                .word XT_ZERO, XT_DEBUG_NEXT, XT_STORE
            # then
5:
.endif
        # else    \ unhandled throw
        .word XT_DOBRANCH, 1f
4:
.if WANT_THROWTXT == YES
            # dup trace.save
            .word XT_DUP, XT_TRACE_SAVE
.endif
            # in-isr? @ if
            .word XT_IN_ISRQ, XT_FETCH, XT_DOCONDBRANCH, 7f
                # isr.disarm if isr# trap- then
                .word XT_ISRDOTDISARM, XT_DOCONDBRANCH, 8f, XT_ISRNUM, XT_TRAP_MINUS
8:
                # drop (exiti)
                .word XT_DROP, XT_EXITI
            # then
7:
.if WANT_DEBUGGER == YES
            # 0 debug.next !
            .word XT_ZERO, XT_DEBUG_NEXT, XT_STORE
.endif
            # \ if not the operator mark failed, unlink from ring, and switch to next task
            # operator? not if
            .word XT_OPERATORQ, XT_NOT, XT_DOCONDBRANCH, 1f
                # task.failed up@ symbol USER_STATUS + !
                .word XT_TASKDOTFAILED, XT_UP_FETCH, XT_DOLITERAL, USER_STATUS, XT_PLUS, XT_STORE
                # up@ task.next if up@ suspend task.load then
                .word XT_UP_FETCH, XT_TASKDOTNEXT, XT_DOCONDBRANCH, 1f, XT_UP_FETCH, XT_SUSPEND, XT_TASK_LOAD
1:
            # then
        # then
    # then ;
    .word XT_EXIT
END THROW
